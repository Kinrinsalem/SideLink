import Foundation
import AVFoundation

/// The view layer owns decoding and presentation. Encoded bytes never enter a web view.
final class VideoRenderer {
    let layer = AVSampleBufferDisplayLayer()
    private var format: CMVideoFormatDescription?
    private var parameterSets: [Data] = []
    private var pending: [(CMSampleBuffer, () -> Void)] = []
    private var requesting = false
    var onError: ((String) -> Void)?

    init() { layer.videoGravity = .resizeAspect }

    func configure(_ description: VideoFormat) throws {
        try description.validate()
        let sets = [description.sps, description.pps]
        if sets == parameterSets { return }
        var result: CMVideoFormatDescription?
        let status = sets[0].withUnsafeBytes { sps in
            sets[1].withUnsafeBytes { pps in
                let pointers = [sps.bindMemory(to: UInt8.self).baseAddress!, pps.bindMemory(to: UInt8.self).baseAddress!]
                let sizes = [sps.count, pps.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault,
                    parameterSetCount: 2, parameterSetPointers: pointers, parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4, formatDescriptionOut: &result)
            }
        }
        guard status == noErr, let result = result else { throw LinkError.message("Unsupported H.264 configuration (\(status)).") }
        let dimensions = CMVideoFormatDescriptionGetDimensions(result)
        guard dimensions.width == description.width, dimensions.height == description.height else {
            throw LinkError.message("Video dimensions do not match the negotiated format.")
        }
        layer.flushAndRemoveImage(); format = result; parameterSets = sets
    }

    func enqueue(_ data: Data, consumed: @escaping () -> Void) throws {
        guard let format = format, !data.isEmpty else { throw LinkError.message("Video arrived before its configuration.") }
        guard pending.count < 2 else { throw LinkError.message("The sender exceeded the video queue limit.") }
        var cursor = 0
        while cursor < data.count {
            guard data.count - cursor >= 4 else { throw LinkError.message("Truncated H.264 frame.") }
            let count = Int(data.uint32(at: cursor)); cursor += 4
            guard count > 0, count <= data.count - cursor else { throw LinkError.message("Invalid H.264 NAL length.") }
            cursor += count
        }
        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil,
            blockLength: data.count, blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
            offsetToData: 0, dataLength: data.count, flags: 0, blockBufferOut: &block)
        guard status == noErr, let block = block else { throw LinkError.message("Could not allocate video buffer (\(status)).") }
        status = data.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: data.count) }
        guard status == noErr else { throw LinkError.message("Could not copy video frame (\(status)).") }
        var sample: CMSampleBuffer?
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        var size = data.count
        status = CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        guard status == noErr, let sample = sample else { throw LinkError.message("Could not create video sample (\(status)).") }
        if let array = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(array, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        pending.append((sample, consumed))
        if !requesting {
            requesting = true
            layer.requestMediaDataWhenReady(on: .main) { [weak self] in self?.drain() }
        }
    }
    private func drain() {
        if layer.status == .failed {
            let message = layer.error?.localizedDescription ?? "Video decoding failed. Reconnect using Compatibility quality."
            reset(); onError?(message); return
        }
        while layer.isReadyForMoreMediaData, !pending.isEmpty {
            let (sample, consumed) = pending.removeFirst()
            layer.enqueue(sample); consumed()
        }
        if pending.isEmpty { layer.stopRequestingMediaData(); requesting = false }
    }
    func reset() {
        layer.stopRequestingMediaData(); requesting = false; pending.removeAll()
        layer.flushAndRemoveImage(); format = nil; parameterSets.removeAll()
    }
}
