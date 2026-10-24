import Foundation
import Network
import VideoToolbox
import CoreMedia

final class TestResult {
    let lock = NSLock()
    private var _value: String?
    func finish(_ value: String) { lock.lock(); if _value == nil { _value = value }; lock.unlock() }
    var value: String? { lock.lock(); defer { lock.unlock() }; return _value }
}

func testTLS(wrongKey: Bool) throws {
    let key = try Data.pairingKey(LinkSecurity.newKey())
    let peerKey = wrongKey ? try Data.pairingKey(LinkSecurity.newKey()) : key
    let parameters = LinkSecurity.parameters(key: key)
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    let queue = DispatchQueue(label: "smoke.listener")
    let ready = DispatchSemaphore(value: 0)
    let result = TestResult()
    var server: SecureConnection?
    listener.stateUpdateHandler = { state in
        if case .ready = state { ready.signal() }
        if case .failed(let error) = state { result.finish("Listener failed: \(error)"); ready.signal() }
    }
    listener.newConnectionHandler = { connection in
        let peer = SecureConnection(connection); server = peer
        peer.onPacket = { packet in
            if packet.kind == .hello { peer.send(Packet(.hello, packet.payload)) }
        }
        peer.start()
    }
    listener.start(queue: queue)
    defer { listener.cancel(); server?.cancel() }
    guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
        throw LinkError.message(result.value ?? "Could not bind local TLS test listener.")
    }
    let client = SecureConnection(NWConnection(host: "127.0.0.1", port: port, using: LinkSecurity.parameters(key: peerKey)))
    defer { client.cancel() }
    let payload = Data("sidelink-authenticated-loopback".utf8)
    client.onReady = {
        if wrongKey { result.finish("FAIL: incorrect key was authenticated") }
        else { client.send(Packet(.hello, payload)) }
    }
    client.onPacket = { packet in
        result.finish(packet.kind == .hello && packet.payload == payload ? "PASS" : "FAIL: payload mismatch")
    }
    client.onClose = { reason in result.finish(wrongKey ? "PASS" : "FAIL: \(reason)") }
    client.start()
    let deadline = Date().addingTimeInterval(wrongKey ? 22 : 8)
    while result.value == nil && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
    guard result.value == "PASS" else { throw LinkError.message(result.value ?? "TLS handshake timed out.") }
    print("PASS: \(wrongKey ? "wrong pairing key rejected" : "authenticated TLS round trip")")
}

func testHardwareVideo() throws {
    let encoder = try VideoEncoder(width: 640, height: 480, quality: .compatibility)
    defer { encoder.stop() }
    let complete = DispatchSemaphore(value: 0)
    let result = TestResult()
    var format: CMVideoFormatDescription?
    var decoder: VTDecompressionSession?
    encoder.onError = { result.finish($0); complete.signal() }
    encoder.onPackets = { packets in
        do {
            for packet in packets {
                if packet.kind == .format {
                    let config = try JSONDecoder().decode(VideoFormat.self, from: packet.payload)
                    try config.validate()
                    let status = config.sps.withUnsafeBytes { sps in config.pps.withUnsafeBytes { pps in
                        CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault, parameterSetCount: 2,
                            parameterSetPointers: [sps.bindMemory(to: UInt8.self).baseAddress!, pps.bindMemory(to: UInt8.self).baseAddress!],
                            parameterSetSizes: [sps.count, pps.count], nalUnitHeaderLength: 4, formatDescriptionOut: &format)
                    } }
                    guard status == noErr, let format = format else { throw LinkError.message("Cannot create decoder format: \(status)") }
                    var callback = VTDecompressionOutputCallbackRecord(decompressionOutputCallback: { refcon, _, status, _, image, _, _ in
                        guard let refcon = refcon else { return }
                        let result = Unmanaged<TestResult>.fromOpaque(refcon).takeUnretainedValue()
                        if status == noErr, let image = image, CVPixelBufferGetWidth(image) == 640, CVPixelBufferGetHeight(image) == 480 {
                            result.finish("PASS")
                        } else { result.finish("Decode failed: \(status)") }
                    }, decompressionOutputRefCon: Unmanaged.passUnretained(result).toOpaque())
                    let created = VTDecompressionSessionCreate(allocator: kCFAllocatorDefault, formatDescription: format,
                        decoderSpecification: [kVTVideoDecoderSpecification_EnableHardwareAcceleratedVideoDecoder: true] as CFDictionary,
                        imageBufferAttributes: nil, outputCallback: &callback, decompressionSessionOut: &decoder)
                    guard created == noErr else { throw LinkError.message("Hardware decoder unavailable: \(created)") }
                } else if packet.kind == .video {
                    guard let format = format, let decoder = decoder else { throw LinkError.message("Video preceded decoder configuration") }
                    var block: CMBlockBuffer?
                    let size = packet.payload.count
                    guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: size,
                        blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: size, flags: 0, blockBufferOut: &block) == noErr,
                        let block = block else { throw LinkError.message("Block allocation failed") }
                    let copied = packet.payload.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: size) }
                    guard copied == noErr else { throw LinkError.message("Buffer copy failed") }
                    var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
                    var sampleSize = size
                    var sample: CMSampleBuffer?
                    let created = CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
                        sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1,
                        sampleSizeArray: &sampleSize, sampleBufferOut: &sample)
                    guard created == noErr, let sample = sample else { throw LinkError.message("Sample creation failed") }
                    let status = VTDecompressionSessionDecodeFrame(decoder, sampleBuffer: sample, flags: [], frameRefcon: nil, infoFlagsOut: nil)
                    VTDecompressionSessionWaitForAsynchronousFrames(decoder)
                    guard status == noErr else { throw LinkError.message("Decode submission failed: \(status)") }
                    complete.signal()
                }
            }
        } catch { result.finish(error.localizedDescription); complete.signal() }
    }
    var pixel: CVPixelBuffer?
    let created = CVPixelBufferCreate(kCFAllocatorDefault, 640, 480, kCVPixelFormatType_32BGRA,
        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pixel)
    guard created == kCVReturnSuccess, let pixel = pixel else { throw LinkError.message("Pixel buffer creation failed") }
    CVPixelBufferLockBaseAddress(pixel, [])
    if let base = CVPixelBufferGetBaseAddress(pixel) { memset(base, 128, CVPixelBufferGetBytesPerRow(pixel) * 480) }
    CVPixelBufferUnlockBaseAddress(pixel, [])
    encoder.encode(pixel)
    let finished = complete.wait(timeout: .now() + 10) == .success
    if let decoder = decoder { VTDecompressionSessionInvalidate(decoder) }
    guard finished, result.value == "PASS" else { throw LinkError.message(result.value ?? "Hardware codec test timed out") }
    print("PASS: H.264 encode (\(encoder.usingHardware ? "hardware" : "software")) → protocol payload → decode (640 × 480)")
}

var failures = 0
let tests: [(String, () throws -> Void)] = [
    ("TLS round trip", { try testTLS(wrongKey: false) }),
    ("TLS wrong key", { try testTLS(wrongKey: true) }),
    ("Hardware video", testHardwareVideo)
]
for (name, test) in tests {
    do { try test() } catch { print("FAIL: \(name): \(error.localizedDescription)"); failures += 1 }
}
exit(failures == 0 ? 0 : 1)
