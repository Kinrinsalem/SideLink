import Foundation
import UIKit
import Network
import Security

@MainActor final class ReceiverModel: ObservableObject {
    @Published var showControls = true
    @Published var confirmKeyRotation = false
    @Published private(set) var copiedKey = false
    @Published var pairingKey = ""
    private var copyReset: Task<Void, Never>?
    @Published var codeSecondsRemaining = 300
    @Published var listening = false
    @Published var connected = false
    @Published var status = "Ready to Set Up"
    @Published var detail = "Start receiving, then connect from SideLink on your Mac."
    @Published var address = ""
    @Published var resolution = ""
    let renderer = VideoRenderer()
    private var listener: NWListener?
    private var pending: [UUID: SecureConnection] = [:]
    private var peer: SecureConnection?
    private var peerID: UUID?
    private var generation = UUID()
    private var pairingWindow = PairingWindow()
    private var codeTimer: Timer?
    private var refreshingCode = false

    init() {
        do { pairingKey = try LinkSecurity.newKey() }
        catch { status = "Could not create pairing code"; detail = error.localizedDescription }
        renderer.onError = { [weak self] message in self?.endPeer(message) }
        codeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkCodeExpiry() }
        }
    }
    var groupedKey: String { pairingKey }

    private func checkCodeExpiry() {
        guard !connected, !refreshingCode else { return }
        codeSecondsRemaining = pairingWindow.secondsRemaining()
        if codeSecondsRemaining == 0 { rotateKey() }
    }

    func copyPairingCode() {
        guard !pairingKey.isEmpty else { return }
        UIPasteboard.general.string = pairingKey
        copyReset?.cancel()
        copiedKey = true
        copyReset = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 1_800_000_000) }
            catch { return }
            self?.copiedKey = false
        }
    }

    func start() {
        guard !listening, !refreshingCode else { return }
        if pairingWindow.secondsRemaining() == 0 { rotateKey(); return }
        do {
            let key = try Data.pairingKey(pairingKey)
            generation = UUID(); let token = generation
            let listener = try NWListener(using: LinkSecurity.parameters(key: key), on: NWEndpoint.Port(rawValue: LinkSecurity.port)!)
            self.listener = listener
            listener.service = NWListener.Service(name: UIDevice.current.name, type: LinkSecurity.service)
            listener.stateUpdateHandler = { [weak self] state in Task { @MainActor in
                guard let self = self, self.generation == token else { return }
                switch state {
                case .ready:
                    self.status = "Ready for your Mac"
                    self.detail = "Connect a USB-C data cable, or keep both devices on the same Wi-Fi."
                    self.address = Self.localAddress()
                case .waiting(let error): self.detail = "Receiver is waiting: \(error.localizedDescription). Allow Local Network access in Settings."
                case .failed(let error): self.stop(); self.status = "Could not start receiver"; self.detail = error.localizedDescription
                default: break
                }
            } }
            listener.newConnectionHandler = { [weak self] connection in Task { @MainActor in
                guard let self = self, self.generation == token else { connection.cancel(); return }
                self.accept(connection)
            } }
            listening = true; status = "Starting receiver…"
            UIApplication.shared.isIdleTimerDisabled = true
            listener.start(queue: .global(qos: .userInitiated))
        } catch { status = "Could not start receiver"; detail = error.localizedDescription }
    }
    private func accept(_ connection: NWConnection) {
        guard listening, peer == nil, pending.count < 2 else { connection.cancel(); return }
        guard pairingWindow.reserveAttempt() else {
            connection.cancel(); rotateKey()
            detail = "A new code was created after the pairing limit. Enter the current code on your Mac."
            return
        }
        status = "Pairing with your Mac…"
        detail = "Checking the six-character code."
        let id = UUID(); let token = generation
        let link = SecureConnection(connection); pending[id] = link
        link.onReady = { [weak self, weak link] in Task { @MainActor in
            guard let self = self, let link = link, self.generation == token, self.listening, self.peer == nil else { link?.cancel(); return }
            self.pending.removeValue(forKey: id)
            self.peer = link; self.peerID = id; self.connected = true; self.showControls = true
            for other in self.pending.values { other.cancel() }; self.pending.removeAll()
            self.status = "Connected securely"; self.detail = "Waiting for your extended desktop…"
            let bounds = UIScreen.main.nativeBounds
            // v0.1 uses landscape so orientation changes cannot invalidate display dimensions.
            let hello = ReceiverHello(name: UIDevice.current.name, width: Int(max(bounds.width, bounds.height)), height: Int(min(bounds.width, bounds.height)))
            do { link.send(try Packet(.hello, json: hello)) }
            catch { self.endPeer(error.localizedDescription) }
        } }
        link.onPacket = { [weak self] packet in Task { @MainActor in
            guard let self = self, self.peerID == id, self.generation == token else { return }
            self.receive(packet)
        } }
        link.onClose = { [weak self] reason in Task { @MainActor in
            guard let self = self, self.generation == token else { return }
            self.pending.removeValue(forKey: id)
            if self.peerID == id { self.endPeer(reason) }
            else if self.peer == nil, self.listening {
                self.status = "Ready to Pair"
                self.detail = "Pairing did not complete. Enter the current code on your Mac."
                if self.pairingWindow.attempts >= PairingWindow.maximumAttempts { self.rotateKey() }
            }
        } }
        link.start()
    }
    private func receive(_ packet: Packet) {
        do {
            switch packet.kind {
            case .format:
                let format = try JSONDecoder().decode(VideoFormat.self, from: packet.payload)
                try renderer.configure(format)
                resolution = "\(format.width) × \(format.height)"
            case .video:
                let id = peerID
                try renderer.enqueue(packet.payload) { [weak self] in
                    guard let self = self, self.peerID == id else { return }
                    self.peer?.send(Packet(.acknowledgement))
                }
            case .stop: endPeer("The Mac ended the session.")
            default: throw LinkError.message("Unexpected message from Mac.")
            }
        } catch { endPeer(error.localizedDescription) }
    }
    func endPeer(_ reason: String) {
        peerID = nil; peer?.cancel(); peer = nil; connected = false
        renderer.reset(); resolution = ""
        status = listening ? "Ready to reconnect" : "Receiver stopped"
        detail = reason
    }
    func stop() {
        generation = UUID(); listening = false
        listener?.cancel(); listener = nil
        for link in pending.values { link.cancel() }; pending.removeAll()
        endPeer("Start receiving when you’re ready.")
        UIApplication.shared.isIdleTimerDisabled = false
    }
    func rotateKey() {
        guard !refreshingCode else { return }
        let resume = listening
        stop()
        copyReset?.cancel()
        copiedKey = false
        refreshingCode = true
        do {
            pairingKey = try LinkSecurity.newKey()
            pairingWindow = PairingWindow(); codeSecondsRemaining = 300
            status = "New Pairing Code"
            detail = "Enter this six-character code on your Mac."
        } catch {
            pairingKey = ""; status = "Could not create a code"; detail = error.localizedDescription
        }
        let token = generation
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            refreshingCode = false
            guard generation == token, !pairingKey.isEmpty else { return }
            if resume { start() }
        }
    }
    private static func localAddress() -> String {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return "Use nearby-device discovery" }
        defer { freeifaddrs(list) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor {
            let interface = item.pointee
            if String(cString: interface.ifa_name) == "en0", let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(address, socklen_t(address.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    return String(cString: hostname)
                }
            }
            cursor = interface.ifa_next
        }
        return "Wi-Fi address unavailable"
    }
}
