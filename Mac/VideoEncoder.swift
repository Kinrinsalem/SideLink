import Foundation
import VideoToolbox
import CoreMedia

final class VideoEncoder {
    private var session: VTCompressionSession?
    private let lock = NSLock()
    private var inFlight = 0
    private var lastAcknowledgement = Date()
    private var sequence: Int64 = 0
    private let width: Int
    private let height: Int
    private let fps: Int
    private(set) var usingHardware = false
    var onPackets: (([Packet]) -> Void)?
    var onError: ((String) -> Void)?

    init(width: Int, height: Int, quality: Quality) throws {
        self.width = width; self.height = height; self.fps = quality.fps
        let callback: VTCompressionOutputCallback = { refcon, _, status, flags, sample in
                guard let refcon = refcon else { return }
                let encoder = Unmanaged<VideoEncoder>.fromOpaque(refcon).takeUnretainedValue()
                guard status == noErr, !flags.contains(.frameDropped), let sample = sample else {
                    encoder.acknowledge()
                    if status != noErr { encoder.onError?("Video encoder failed (\(status)).") }
                    return
                }
                encoder.output(sample)
            }
        func create(hardware: Bool) -> OSStatus {
            let specification = hardware ? [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] :
                [kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder: false]
            return VTCompressionSessionCreate(allocator: kCFAllocatorDefault, width: Int32(width), height: Int32(height),
                codecType: kCMVideoCodecType_H264, encoderSpecification: specification as CFDictionary,
                imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: callback,
                refcon: Unmanaged.passUnretained(self).toOpaque(), compressionSessionOut: &session)
        }
        var status = create(hardware: true)
        if status != noErr { status = create(hardware: false) }
        guard status == noErr, let session = session else { throw LinkError.message("H.264 encoding is unavailable (\(status)). Try running the app directly on the Mac.") }
        var accelerated: CFTypeRef?
        VTSessionCopyProperty(session, key: kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, allocator: nil, valueOut: &accelerated)
        usingHardware = (accelerated as? Bool) == true
        do {
            try set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
            try set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
            try set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_Baseline_AutoLevel)
            try set(kVTCompressionPropertyKey_AverageBitRate, quality.bitrate as CFNumber)
            try set(kVTCompressionPropertyKey_ExpectedFrameRate, quality.fps as CFNumber)
            try set(kVTCompressionPropertyKey_MaxKeyFrameInterval, (quality.fps * 2) as CFNumber)
            let prepared = VTCompressionSessionPrepareToEncodeFrames(session)
            guard prepared == noErr else { throw LinkError.message("Could not prepare the video encoder (\(prepared)).") }
        } catch { VTCompressionSessionInvalidate(session); self.session = nil; throw error }
    }
    private func set(_ key: CFString, _ value: CFTypeRef) throws {
        guard let session = session else { return }
        let result = VTSessionSetProperty(session, key: key, value: value)
        guard result == noErr else { throw LinkError.message("Encoder setting failed: \(key) (\(result)).") }
    }
    func encode(_ buffer: CVPixelBuffer) {
        guard let session = session else { return }
        lock.lock()
        guard inFlight < 2 else {
            let stalled = Date().timeIntervalSince(lastAcknowledgement) > 10
            lock.unlock()
            if stalled { onError?("The receiver stopped consuming frames.") }
            return
        }
        if inFlight == 0 { lastAcknowledgement = Date() }
        inFlight += 1; lock.unlock()
        let time = CMTime(value: sequence, timescale: CMTimeScale(fps)); sequence += 1
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: buffer, presentationTimeStamp: time,
            duration: CMTime(value: 1, timescale: CMTimeScale(fps)), frameProperties: nil, sourceFrameRefcon: nil, infoFlagsOut: nil)
        if status != noErr { acknowledge(); onError?("Could not encode frame (\(status)).") }
    }
    func acknowledge() {
        lock.lock(); inFlight = max(0, inFlight - 1); lastAcknowledgement = Date(); lock.unlock()
    }
    private func output(_ sample: CMSampleBuffer) {
        do {
            guard let format = CMSampleBufferGetFormatDescription(sample), let block = CMSampleBufferGetDataBuffer(sample) else {
                throw LinkError.message("Encoder produced an incomplete frame.")
            }
            var packets: [Packet] = []
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
            let keyframe = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
            if keyframe {
                var sets: [Data] = []
                for index in 0..<2 {
                    var pointer: UnsafePointer<UInt8>?
                    var count = 0
                    let result = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: index,
                        parameterSetPointerOut: &pointer, parameterSetSizeOut: &count, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
                    guard result == noErr, let pointer = pointer else { throw LinkError.message("H.264 parameter sets are missing.") }
                    sets.append(Data(bytes: pointer, count: count))
                }
                packets.append(try Packet(.format, json: VideoFormat(width: width, height: height, sps: sets[0], pps: sets[1])))
            }
            var data = Data(count: CMBlockBufferGetDataLength(block))
            let result = data.withUnsafeMutableBytes {
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
            }
            guard result == noErr else { throw LinkError.message("Could not read compressed frame.") }
            packets.append(Packet(.video, data)); onPackets?(packets)
        } catch { acknowledge(); onError?(error.localizedDescription) }
    }
    func stop() {
        if let session = session { VTCompressionSessionInvalidate(session); self.session = nil }
    }
    deinit { stop() }
}
