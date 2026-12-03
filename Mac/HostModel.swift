import Foundation
import AppKit
import Network
import CoreGraphics
import Combine

enum ConnectionMode: String, CaseIterable, Identifiable {
    case auto = "Auto", usb = "USB-C", wifi = "Wi-Fi"
    var id: String { rawValue }
}
struct NearbyReceiver: Identifiable {
    var id: String
    var name: String
    var endpoint: NWEndpoint
}

@MainActor final class HostModel: ObservableObject {
    @Published var mode: ConnectionMode = .auto
    @Published var quality: Quality = .balanced
    @Published var pairingKey = ""
    @Published var manualAddress = ""
    @Published var nearby: [NearbyReceiver] = []
    @Published var selectedReceiver = ""
    @Published var usbDevices: [USBDevice] = []
    @Published var selectedUSB: Int = -1
    @Published var status = "Ready to extend your desktop"
    @Published var detail = "Open SideLink on your iPad to get started."
    @Published var needsScreenRecordingPermission = false
    @Published var active = false
    @Published var streaming = false
    @Published var stopping = false
    @Published var activeTransport = "—"
    @Published var dimensions = "—"
    @Published var framesPerSecond = 0
    @Published var encoderMode = "—"
    @Published var allowWiFiFallback = false
    @Published var discoveryError: String?
    @Published var usbMessage = "Connect a USB-C data cable, unlock your iPad, and trust this Mac."

    private var browser: NWBrowser?
    private var link: SecureConnection?
    private var tunnel: USBTunnel?
    private var display = SideLinkVirtualDisplayController()
    private var capture: DisplayCapture?
    private var encoder: VideoEncoder?
    private var sessionID = UUID()
    private var startingCapture = false
    private var acknowledgements = 0
    private var statsTimer: Timer?
    private var sessionQuality: Quality = .balanced
    private var startTask: Task<Void, Never>?
    private var scanningUSB = false
    private var stageTimeout: Task<Void, Never>?

    func discover() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: LinkSecurity.service, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.nearby = results.map { result in
                    let name: String
                    if case .service(let service, _, _, _) = result.endpoint { name = service } else { name = "iPad" }
                    return NearbyReceiver(id: String(describing: result.endpoint), name: name, endpoint: result.endpoint)
                }.sorted { $0.name < $1.name }
                if !self.nearby.contains(where: { $0.id == self.selectedReceiver }) { self.selectedReceiver = self.nearby.first?.id ?? "" }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed(let error) = state { Task { @MainActor in self?.discoveryError = error.localizedDescription } }
            if case .waiting(let error) = state { Task { @MainActor in self?.discoveryError = "Discovery waiting: \(error.localizedDescription). You can also enter the iPad address." } }
        }
        self.browser = browser; browser.start(queue: .global(qos: .utility))
        refreshUSB()
    }
    func refreshUSB() {
        guard !scanningUSB else { return }
        scanningUSB = true
        Task {
            let result = await Task.detached { Result { try USBMux.devices() } }.value
            scanningUSB = false
            switch result {
            case .success(let devices):
                usbDevices = devices
                if !devices.contains(where: { $0.id == selectedUSB }) { selectedUSB = devices.first?.id ?? -1 }
                usbMessage = devices.isEmpty ? "No USB iPad found. Use a data cable, unlock it, and trust this Mac in Finder." : "\(devices.count) USB device(s) found. Keep the iPad receiver open."
            case .failure(let error): usbMessage = error.localizedDescription
            }
        }
    }

    func connect(forceWiFi: Bool = false) {
        guard !active, !stopping else { return }
        let key: Data
        do { key = try Data.pairingKey(pairingKey) }
        catch { status = "Check the pairing code"; detail = error.localizedDescription; return }
        // macOS remains the source of truth; this flag only remembers showing the prompt.
        if !CGPreflightScreenCaptureAccess() {
            let defaults = UserDefaults.standard
            let requestKey = "screenRecordingPermissionRequested"
            if !defaults.bool(forKey: requestKey) {
                defaults.set(true, forKey: requestKey)
                _ = CGRequestScreenCaptureAccess()
            }
            guard CGPreflightScreenCaptureAccess() else {
                needsScreenRecordingPermission = true
                status = "Screen Recording permission needed"
                detail = "Allow SideLink in Screen Recording settings, then reopen the installed app if macOS asks. If it is already enabled after an update, remove the old entry and add the installed SideLink app again."
                return
            }
        }
        needsScreenRecordingPermission = false
        sessionID = UUID(); let token = sessionID
        active = true; streaming = false; startingCapture = false
        status = "Connecting…"; detail = "Opening the connection to your iPad."
        sessionQuality = quality
        let usb = forceWiFi || mode == .wifi ? nil : usbDevices.first { $0.id == selectedUSB }
        if mode == .usb && usb == nil && !forceWiFi {
            active = false; status = "No USB device selected"; detail = usbMessage; return
        }
        if let usb = usb {
            activeTransport = "USB-C"
            status = "Opening USB…"
            detail = "Checking the cable and the iPad receiver."
            armDeadline(seconds: 12, reason: "USB did not open. Unlock the iPad, keep SideLink receiving, and reconnect the data cable.", token: token)
            Task { [self] in
                let result = await Task.detached { Result { try USBMux.connect(device: usb, port: LinkSecurity.port) } }.value
                guard sessionID == token, active else {
                    if case .success(let fd) = result { Darwin.close(fd) }; return
                }
                switch result {
                case .success(let fd):
                    status = "Preparing USB…"; detail = "The iPad receiver answered. Opening its encrypted connection."
                    let tunnel = USBTunnel(fd: fd); self.tunnel = tunnel
                    tunnel.onFailure = { [weak self] reason in Task { @MainActor in self?.failed(reason, token: token) } }
                    tunnel.start { [weak self] result in
                        Task { @MainActor in
                            guard let self = self, self.sessionID == token, self.active else { tunnel.stop(); return }
                            switch result {
                            case .success(let port): self.open(.hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!), key: key, token: token)
                            case .failure(let error): self.failed(error.localizedDescription, token: token)
                            }
                        }
                    }
                case .failure(let error): failed(error.localizedDescription, token: token)
                }
            }
        } else {
            activeTransport = "Wi-Fi"
            let address = manualAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            let endpoint = address.isEmpty ? nearby.first(where: { $0.id == selectedReceiver })?.endpoint :
                NWEndpoint.hostPort(host: NWEndpoint.Host(address), port: NWEndpoint.Port(rawValue: LinkSecurity.port)!)
            guard let endpoint = endpoint else {
                active = false; status = "Choose an iPad"; detail = "Start receiving on the iPad, or enter its Wi-Fi address."; return
            }
            open(endpoint, key: key, token: token)
        }
    }
    private func open(_ endpoint: NWEndpoint, key: Data, token: UUID) {
        status = "Pairing…"
        detail = "Checking the six-character code. Keep SideLink open on your iPad."
        armDeadline(seconds: 12, reason: "Pairing did not complete. Check the code on your iPad. Both apps must be updated to the six-character version.", token: token)
        let link = SecureConnection(NWConnection(to: endpoint, using: LinkSecurity.parameters(key: key)))
        self.link = link
        link.onReady = { [weak self] in Task { @MainActor in
            guard let self = self, self.sessionID == token else { return }
            self.status = "Paired"; self.detail = "Waiting for the iPad’s display settings."
            self.armDeadline(seconds: 5, reason: "The iPad paired but did not send display settings. Reopen the receiver and check both app versions.", token: token)
        } }
        link.onProgress = { [weak self] message in Task { @MainActor in
            guard let self = self, self.sessionID == token, self.active else { return }
            self.detail = message
        } }
        link.onPacket = { [weak self] packet in Task { @MainActor in self?.received(packet, token: token) } }
        link.onClose = { [weak self] reason in Task { @MainActor in self?.failed(reason, token: token) } }
        link.start()
    }
    private func received(_ packet: Packet, token: UUID) {
        guard sessionID == token, active else { return }
        do {
            switch packet.kind {
            case .hello:
                guard !startingCapture, !streaming else { throw LinkError.message("Unexpected duplicate receiver handshake.") }
                let hello = try JSONDecoder().decode(ReceiverHello.self, from: packet.payload)
                try hello.validate()
                startingCapture = true
                status = "Preparing Display…"; detail = "Creating the extended desktop on your Mac."
                armDeadline(seconds: 20, reason: "The devices paired, but macOS did not start the display stream. Check Screen Recording permission and try Compatibility quality.", token: token)
                startTask = Task { await startDisplay(hello, token: token) }
            case .acknowledgement:
                guard packet.payload.isEmpty, streaming || startingCapture else { throw LinkError.message("Unexpected frame acknowledgement.") }
                encoder?.acknowledge(); acknowledgements += 1
            case .stop: failed("The iPad ended the session.", token: token)
            default: throw LinkError.message("Unexpected message from receiver.")
            }
        } catch { failed(error.localizedDescription, token: token) }
    }
    private func startDisplay(_ hello: ReceiverHello, token: UUID) async {
        do {
            let (width, height) = sessionQuality.dimensions(width: hello.width, height: hello.height)
            try display.start(withWidth: UInt(width), height: UInt(height), fps: UInt(sessionQuality.fps))
            let encoder = try VideoEncoder(width: width, height: height, quality: sessionQuality)
            self.encoder = encoder
            encoderMode = encoder.usingHardware ? "Hardware H.264" : "Software H.264 · reduced performance"
            encoder.onPackets = { [weak self] packets in Task { @MainActor in
                guard let self = self, self.sessionID == token, self.active else { return }
                self.link?.send(packets)
            } }
            encoder.onError = { [weak self] error in Task { @MainActor in self?.failed(error, token: token) } }
            let capture = DisplayCapture(); self.capture = capture
            capture.onError = { [weak self] error in Task { @MainActor in self?.failed(error, token: token) } }
            try Task.checkCancellation()
            try await capture.start(displayID: display.displayID, width: width, height: height, quality: sessionQuality, encoder: encoder)
            try Task.checkCancellation()
            guard sessionID == token else { return }
            stageTimeout?.cancel(); stageTimeout = nil
            startingCapture = false; streaming = true
            status = "Connected"
            detail = "Drag a window onto SideLink iPad. Arrange it in System Settings → Displays."
            dimensions = "\(width) × \(height)"
            statsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in
                guard let self = self else { return }
                self.framesPerSecond = self.acknowledgements; self.acknowledgements = 0
            } }
        } catch { if sessionID == token { failed(error.localizedDescription, token: token) } }
    }
    private func failed(_ reason: String, token: UUID) {
        guard sessionID == token, active else { return }
        let fallback = activeTransport == "USB-C" && allowWiFiFallback && mode == .auto
        Task {
            guard sessionID == token, active else { return }
            await stopSession()
            status = "Couldn’t Connect"; detail = reason
            if fallback { connect(forceWiFi: true) }
        }
    }
    private func armDeadline(seconds: UInt64, reason: String, token: UUID) {
        stageTimeout?.cancel()
        stageTimeout = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: seconds * 1_000_000_000) } catch { return }
            self?.failed(reason, token: token)
        }
    }
    func disconnect() { Task { await stopSession(); status = "Ready to reconnect"; detail = "Choose your connection and select Connect." } }
    func switchTransport() { Task { await stopSession(); connect() } }
    private func stopSession() async {
        guard !stopping else { return }
        stageTimeout?.cancel(); stageTimeout = nil
        stopping = true; active = false; streaming = false; sessionID = UUID()
        startTask?.cancel()
        let previousTask = startTask; startTask = nil
        link?.cancel(); link = nil; tunnel?.stop(); tunnel = nil
        // Wait for an in-progress SCStream start before destroying its display.
        await previousTask?.value
        if let capture = capture { await capture.stop() }
        capture = nil; encoder?.stop(); encoder = nil; display.stop()
        statsTimer?.invalidate(); statsTimer = nil
        framesPerSecond = 0; acknowledgements = 0; dimensions = "—"; activeTransport = "—"
        startingCapture = false; stopping = false
        encoderMode = "—"
    }
    func stopForDesktopExit() async { await stopSession() }
    func openScreenRecordingSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
    func openDisplaySettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.displays")!) }
}
