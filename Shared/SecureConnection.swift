import Foundation
import Network
import Security

enum LinkSecurity {
    static let port: UInt16 = 9847
    static let service = "_sidelink._tcp"
    static func parameters(key: Data) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        // PSK authentication avoids a cloud account or an unverified self-signed certificate.
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: 0x00A8)!)
        let identity = Data("SideLink-v1".utf8)
        key.withUnsafeBytes { k in
            identity.withUnsafeBytes { i in
                sec_protocol_options_add_pre_shared_key(options, DispatchData(bytes: k) as __DispatchData, DispatchData(bytes: i) as __DispatchData)
            }
        }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.includePeerToPeer = false
        return parameters
    }

    static func newKey() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw LinkError.message("Could not generate a secure pairing key.")
        }
        return bytes.map { String(format: "%02X", $0) }.joined()
    }
}

/// All network callbacks and framing are serialized on this connection's queue.
final class SecureConnection {
    let connection: NWConnection
    private let queue = DispatchQueue(label: "app.sidelink.connection")
    private var parser = PacketParser()
    private var closed = false
    private var ready = false
    private var lastReceived = Date()
    private var heartbeat: DispatchSourceTimer?
    var onReady: (() -> Void)?
    var onPacket: ((Packet) -> Void)?
    var onClose: ((String) -> Void)?

    init(_ connection: NWConnection) { self.connection = connection }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self, !self.closed else { return }
            switch state {
            case .ready:
                self.ready = true; self.lastReceived = Date(); self.onReady?(); self.receive()
            case .failed(let error): self.finish("Connection failed: \(error.localizedDescription). Check the pairing key and device trust.")
            case .cancelled: self.finish("Disconnected.")
            default: break
            }
        }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 3, repeating: 3)
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            if Date().timeIntervalSince(self.lastReceived) > 15 { self.finish("Connection timed out.") }
            else if self.ready { self.send(Packet(.ping)) }
        }
        heartbeat = timer; timer.resume()
        connection.start(queue: queue)
    }

    func send(_ packet: Packet, completion: ((Bool) -> Void)? = nil) {
        send([packet], completion: completion)
    }
    func send(_ packets: [Packet], completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self, !self.closed, self.ready else { completion?(false); return }
            do {
                var data = Data()
                for packet in packets { data.append(try packet.encoded()) }
                self.connection.send(content: data, completion: .contentProcessed { [weak self] error in
                    completion?(error == nil)
                    if let error = error { self?.finish(error.localizedDescription) }
                })
            } catch { completion?(false); self.finish(error.localizedDescription) }
        }
    }
    func cancel() { queue.async { [weak self] in self?.finish("Disconnected.") } }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, complete, error in
            guard let self = self, !self.closed else { return }
            do {
                if let data = data, !data.isEmpty {
                    for packet in try self.parser.append(data) {
                        self.lastReceived = Date()
                        switch packet.kind {
                        case .ping: self.send(Packet(.pong))
                        case .pong: break
                        default: self.onPacket?(packet)
                        }
                    }
                }
                if let error = error { self.finish(error.localizedDescription) }
                else if complete { self.finish("The other device disconnected.") }
                else { self.receive() }
            } catch { self.finish(error.localizedDescription) }
        }
    }
    private func finish(_ reason: String) {
        guard !closed else { return }
        closed = true; heartbeat?.cancel(); heartbeat = nil
        connection.stateUpdateHandler = nil; connection.cancel()
        onClose?(reason)
        onReady = nil; onPacket = nil; onClose = nil
    }
    deinit { heartbeat?.cancel(); connection.cancel() }
}
