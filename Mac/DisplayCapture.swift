import Foundation
import ScreenCaptureKit
import CoreMedia

final class DisplayCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private let frames = DispatchQueue(label: "app.sidelink.capture", qos: .userInitiated)
    private var encoder: VideoEncoder?
    var onError: ((String) -> Void)?

    func start(displayID: CGDirectDisplayID, width: Int, height: Int, quality: Quality, encoder: VideoEncoder) async throws {
        var display: SCDisplay?
        for _ in 0..<20 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            display = content.displays.first { $0.displayID == displayID }
            if display != nil { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard let display = display else { throw LinkError.message("The extended display did not appear in screen capture.") }
        self.encoder = encoder
        let config = SCStreamConfiguration()
        config.width = width; config.height = height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(quality.fps))
        config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        config.queueDepth = 3; config.showsCursor = true
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: self)
        self.stream = stream
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: frames)
        try await stream.startCapture()
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: raw) == .complete,
              let buffer = sample.imageBuffer else { return }
        encoder?.encode(buffer)
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { onError?(error.localizedDescription) }
    func stop() async {
        if let stream = stream { try? await stream.stopCapture(); self.stream = nil }
        frames.sync { encoder?.stop(); encoder = nil }
    }
}
