import Foundation
import Network
import Darwin

struct USBDevice: Identifiable, Hashable {
    let id: Int
    let serial: String
    var label: String { "USB device · \(serial.suffix(8))" }
}

/// macOS usbmuxd carries a TCP port on a trusted iPad over the USB cable.
/// No network-connected usbmux devices are accepted for wired mode.
enum USBMux {
    private static func socketToDaemon() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw failure("Open USB service") }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array("/var/run/usbmuxd".utf8CString)
        withUnsafeMutableBytes(of: &address.sun_path) { target in
            for (i, byte) in path.enumerated() { target[i] = UInt8(bitPattern: byte) }
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { Darwin.close(fd); throw failure("Connect to macOS USB service") }
        var timeout = timeval(tv_sec: 4, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    static func devices() throws -> [USBDevice] {
        let fd = try socketToDaemon(); defer { Darwin.close(fd) }
        let response = try request(["MessageType": "ListDevices"], fd: fd)
        let list = response["DeviceList"] as? [[String: Any]] ?? []
        return list.compactMap { item in
            guard let properties = item["Properties"] as? [String: Any],
                  properties["ConnectionType"] as? String == "USB",
                  let id = item["DeviceID"] as? Int,
                  let serial = properties["SerialNumber"] as? String else { return nil }
            return USBDevice(id: id, serial: serial)
        }
    }

    static func connect(device: USBDevice, port: UInt16) throws -> Int32 {
        // Re-list to ensure the device has not been replaced by a network route.
        guard try devices().contains(device) else { throw LinkError.message("The USB device was unplugged. Reconnect and refresh.") }
        let fd = try socketToDaemon()
        do {
            let result = try request(["MessageType": "Connect", "DeviceID": device.id, "PortNumber": Int(port.bigEndian)], fd: fd)
            guard result["Number"] as? Int == 0 else {
                throw LinkError.message("USB connection refused. Unlock the iPad, trust this Mac in Finder, and start the SideLink receiver.")
            }
            var timeout = timeval(tv_sec: 0, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            // Keep a bounded write timeout so stalled peers cannot retain a worker forever.
            return fd
        } catch { Darwin.close(fd); throw error }
    }

    private static func request(_ values: [String: Any], fd: Int32) throws -> [String: Any] {
        var values = values
        values["ClientVersionString"] = "SideLink/0.1"
        values["ProgName"] = "SideLink"
        values["kLibUSBMuxVersion"] = 3
        let body = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        var header = Data()
        for value: UInt32 in [UInt32(body.count + 16), 1, 8, 1] {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { header.append(contentsOf: $0) }
        }
        try writeAll(header + body, fd: fd)
        let responseHeader = try readExactly(16, fd: fd)
        func word(_ offset: Int) -> UInt32 {
            UInt32(responseHeader[offset]) | UInt32(responseHeader[offset + 1]) << 8 |
            UInt32(responseHeader[offset + 2]) << 16 | UInt32(responseHeader[offset + 3]) << 24
        }
        let length = Int(word(0))
        guard (16...1_048_576).contains(length), word(4) == 1, word(8) == 8 else {
            throw LinkError.message("Unexpected response from the macOS USB service.")
        }
        let data = try readExactly(length - 16, fd: fd)
        guard let dictionary = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw LinkError.message("Invalid USB service response.")
        }
        return dictionary
    }

    static func writeAll(_ data: Data, fd: Int32) throws {
        try data.withUnsafeBytes { bytes in
            var written = 0
            while written < bytes.count {
                let count = Darwin.write(fd, bytes.baseAddress!.advanced(by: written), bytes.count - written)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { throw failure("USB write") }
                written += count
            }
        }
    }
    private static func readExactly(_ count: Int, fd: Int32) throws -> Data {
        var data = Data(count: count)
        try data.withUnsafeMutableBytes { bytes in
            var received = 0
            while received < count {
                let n = Darwin.read(fd, bytes.baseAddress!.advanced(by: received), count - received)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw failure("USB read") }
                received += n
            }
        }
        return data
    }
    private static func failure(_ operation: String) -> LinkError {
        .message("\(operation): \(String(cString: strerror(errno)))")
    }
}

/// Loopback adapter lets Network.framework run the same end-to-end TLS session
/// over usbmux's connected file descriptor. The adapter never sees plaintext.
final class USBTunnel {
    private let fd: Int32
    private let queue = DispatchQueue(label: "app.sidelink.usb.proxy")
    private let writes = DispatchQueue(label: "app.sidelink.usb.write")
    private let group = DispatchGroup()
    private var listener: NWListener?
    private var peer: NWConnection?
    private var stopped = false
    private var startupTimeout: DispatchWorkItem?
    var onFailure: ((String) -> Void)?

    init(fd: Int32) { self.fd = fd }

    func start(completion: @escaping (Result<UInt16, Error>) -> Void) {
        queue.async { [self] in
            do {
                let parameters = NWParameters.tcp
                parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
                let listener = try NWListener(using: parameters)
                self.listener = listener
                var reported = false
                let timeout = DispatchWorkItem { [weak self] in
                    guard let self = self, !self.stopped, !reported else { return }
                    reported = true
                    completion(.failure(LinkError.message("The local USB bridge did not start.")))
                    self.finish()
                }
                self.startupTimeout = timeout
                self.queue.asyncAfter(deadline: .now() + 5, execute: timeout)
                listener.stateUpdateHandler = { [weak self] state in
                    guard let self = self else { return }
                    switch state {
                    case .ready:
                        if !reported, let port = self.listener?.port { reported = true; self.startupTimeout?.cancel(); completion(.success(port.rawValue)) }
                    case .failed(let error):
                        if !reported { reported = true; completion(.failure(error)) }; self.finish()
                    default: break
                    }
                }
                listener.newConnectionHandler = { [weak self] peer in self?.accept(peer) }
                listener.start(queue: self.queue)
            } catch { completion(.failure(error)); self.finish() }
        }
    }

    private func accept(_ connection: NWConnection) {
        guard !stopped, peer == nil else { connection.cancel(); return }
        peer = connection
        connection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready: self.readUSB(into: connection); self.readNetwork(connection)
            case .failed(let error), .waiting(let error):
                self.onFailure?("The local USB bridge failed: \(error.localizedDescription)"); self.finish()
            case .cancelled: self.finish()
            default: break
            }
        }
        connection.start(queue: queue)
    }

    private func readUSB(into connection: NWConnection) {
        let fd = fd
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            defer { group.leave(); stop() }
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while true {
                let count = Darwin.read(fd, &buffer, buffer.count)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { return }
                let semaphore = DispatchSemaphore(value: 0)
                connection.send(content: Data(buffer.prefix(count)), completion: .contentProcessed { _ in semaphore.signal() })
                guard semaphore.wait(timeout: .now() + 10) == .success else { return }
            }
        }
    }
    private func readNetwork(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, complete, error in
            guard let self = self, !self.stopped else { return }
            guard let data = data, !data.isEmpty else {
                if complete || error != nil { self.finish() } else { self.readNetwork(connection) }
                return
            }
            self.group.enter()
            self.writes.async {
                defer { self.group.leave() }
                do {
                    try USBMux.writeAll(data, fd: self.fd)
                    self.queue.async {
                        if complete || error != nil { self.finish() }
                        else if !self.stopped { self.readNetwork(connection) }
                    }
                } catch { self.stop() }
            }
        }
    }
    func stop() { queue.async { [self] in finish() } }
    private func finish() {
        guard !stopped else { return }
        stopped = true; startupTimeout?.cancel(); startupTimeout = nil
        listener?.stateUpdateHandler = nil; listener?.newConnectionHandler = nil
        listener?.cancel(); listener = nil
        peer?.stateUpdateHandler = nil; peer?.cancel(); peer = nil
        shutdown(fd, SHUT_RDWR)
        let fd = fd
        group.notify(queue: queue) { Darwin.close(fd) }
    }
}
