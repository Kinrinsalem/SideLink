import Foundation
import AppKit
import Combine

@MainActor final class DesktopEngine {
    let model = HostModel()
    private var timer: Timer?
    private var lastSnapshot = Data()

    func start() {
        model.discover()
        snapshot()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.snapshot() }
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            while let line = readLine() {
                guard line.utf8.count <= 16_384,
                      let data = line.data(using: .utf8),
                      let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                Task { @MainActor in self?.command(message) }
            }
            Task { @MainActor in
                await self?.model.stopForDesktopExit()
                exit(0)
            }
        }
    }
    private func emit(_ object: [String: Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        data.append(10); FileHandle.standardOutput.write(data)
    }
    func snapshot() {
        let state: [String: Any] = [
            "type": "state", "platform": "mac", "ready": true,
            "active": model.active, "streaming": model.streaming, "stopping": model.stopping,
            "status": model.status == "Ready to extend your desktop" ? "Waiting for your tablet" : model.status,
            "detail": model.detail, "transport": model.activeTransport, "dimensions": model.dimensions,
            "fps": model.framesPerSecond, "needsPermission": model.needsScreenRecordingPermission,
            "usbSupported": true, "usbMessage": model.usbMessage,
            "usbDevices": model.usbDevices.map { ["id": String($0.id), "name": $0.label] },
            "nearby": model.nearby.map { ["id": $0.id, "name": $0.name] },
            "displays": [], "needsDisplaySetup": false, "discoveryError": model.discoveryError ?? ""
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]), data != lastSnapshot else { return }
        lastSnapshot = data; emit(state)
    }
    func command(_ request: [String: Any]) {
        let id = request["id"] as? Int ?? 0
        let action = request["action"] as? String ?? ""
        let settings = request["settings"] as? [String: Any] ?? [:]
        switch action {
        case "refresh": model.refreshUSB(); lastSnapshot = Data()
        case "connect":
            guard !model.active, !model.stopping else { emit(["type":"result","id":id,"ok":false,"error":"Disconnect before starting another session."]); return }
            let mode = settings["mode"] as? String ?? "auto"
            model.mode = mode == "usb" ? .usb : mode == "wifi" ? .wifi : .auto
            model.quality = Quality(rawValue: settings["quality"] as? String ?? "Balanced") ?? .balanced
            model.pairingKey = settings["code"] as? String ?? ""
            model.manualAddress = settings["address"] as? String ?? ""
            model.selectedReceiver = settings["receiverId"] as? String ?? model.nearby.first?.id ?? ""
            model.selectedUSB = Int(settings["usbId"] as? String ?? "") ?? model.usbDevices.first?.id ?? -1
            model.allowWiFiFallback = settings["fallback"] as? Bool ?? false
            model.connect()
        case "disconnect": model.disconnect()
        case "permission": model.openScreenRecordingSettings()
        case "displaySettings": model.openDisplaySettings()
        case "diagnostics":
            emit(["type":"result","id":id,"ok":true,"text":"SideLink desktop 0.3.0\nmacOS \(ProcessInfo.processInfo.operatingSystemVersionString)\nState: \(model.status)\nTransport: \(model.activeTransport)\nResolution: \(model.dimensions)\nEncoder: \(model.encoderMode)\n\(model.detail)"]); return
        case "quit": Task { await model.stopForDesktopExit(); exit(0) }
        default: emit(["type":"result","id":id,"ok":false,"error":"Unsupported action."]); return
        }
        snapshot(); emit(["type":"result","id":id,"ok":true])
    }
}

@main struct SideLinkEngineMain {
    @MainActor static func main() {
        let engine = DesktopEngine()
        engine.start()
        withExtendedLifetime(engine) { RunLoop.main.run() }
    }
}
