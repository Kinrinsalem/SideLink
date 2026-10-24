import Foundation
import UIKit
import Network
import Security

@MainActor final class ReceiverModel: ObservableObject {
    @Published var showControls = true
    @Published var pairingKey = ""
    @Published var listening = false
    @Published var connected = false
    @Published var status = "Make room for your Mac."
    @Published var detail = "Start receiving, then connect from SideLink on your Mac."
    @Published var address = ""
    @Published var resolution = ""
    let renderer = VideoRenderer()
    private var listener: NWListener?
    private var pending: [UUID: SecureConnection] = [:]
    private var peer: SecureConnection?
    private var peerID: UUID?
    private var generation = UUID()

    init() {
        do { pairingKey = try PairingStore.loadOrCreate() }
        catch { status = "Could not load pairing key"; detail = error.localizedDescription }
        renderer.onError = { [weak self] message in self?.endPeer(message) }
    }
    var groupedKey: String {
        stride(from: 0, to: pairingKey.count, by: 4).map { start in
            let a = pairingKey.index(pairingKey.startIndex, offsetBy: start)
            let b = pairingKey.index(a, offsetBy: min(4, pairingKey.count - start))
            return String(pairingKey[a..<b])
        }.joined(separator: " ")
    }

    func start() {
        guard !listening else { return }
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
        guard listening, peer == nil, pending.count < 3 else { connection.cancel(); return }
        let id = UUID(); let token = generation
        let link = SecureConnection(connection); pending[id] = link
        link.onReady = { [weak self, weak link] in Task { @MainActor in
            guard let self = self, let link = link, self.generation == token, self.listening, self.peer == nil else { link?.cancel(); return }
            self.pending.removeValue(forKey: id)
            self.peer = link; self.peerID = id; self.connected = true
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
        stop()
        do { pairingKey = try PairingStore.replace(); status = "New pairing key created"; detail = "Previous keys can no longer connect. Enter the new key on your Mac." }
        catch { status = "Could not replace key"; detail = error.localizedDescription }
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

enum PairingStore {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.sidelink.receiver", kSecAttrAccount as String: "pairing-key"]
    }
    static func loadOrCreate() throws -> String {
        var q = query; q[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let key = String(data: data, encoding: .utf8) {
            _ = try Data.pairingKey(key); return key
        }
        guard status == errSecItemNotFound else { throw LinkError.message("Keychain read failed (\(status)).") }
        return try replace()
    }
    static func replace() throws -> String {
        let key = try LinkSecurity.newKey()
        let attributes: [String: Any] = [kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw LinkError.message("Keychain write failed (\(status)).") }
        return key
    }
}
