import Foundation

enum LinkError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

enum PacketKind: UInt8 { case hello = 1, format = 2, video = 3, acknowledgement = 4, ping = 5, pong = 6, stop = 7 }

struct Packet {
    let kind: PacketKind
    let payload: Data
    static let maximumSize = 4 * 1024 * 1024

    init(_ kind: PacketKind, _ payload: Data = Data()) { self.kind = kind; self.payload = payload }
    init<T: Encodable>(_ kind: PacketKind, json: T) throws { self.init(kind, try JSONEncoder().encode(json)) }

    func encoded() throws -> Data {
        guard payload.count < Self.maximumSize else { throw LinkError.message("Packet is too large.") }
        var output = Data()
        output.appendUInt32(UInt32(payload.count + 1))
        output.append(kind.rawValue)
        output.append(payload)
        return output
    }
}

/// Incremental parser: TCP may split or coalesce any message boundary.
struct PacketParser {
    private var buffer = Data()
    mutating func append(_ data: Data) throws -> [Packet] {
        guard data.count <= Packet.maximumSize + 4 else { throw LinkError.message("Receive chunk is too large.") }
        buffer.append(data)
        var packets: [Packet] = []
        var consumed = 0
        while buffer.count - consumed >= 4 {
            let length = Int(buffer.uint32(at: consumed))
            guard length >= 1, length <= Packet.maximumSize else { throw LinkError.message("Invalid frame length.") }
            guard buffer.count - consumed >= length + 4 else { break }
            guard let kind = PacketKind(rawValue: buffer[buffer.startIndex + consumed + 4]) else {
                throw LinkError.message("Unknown message type. Update both apps.")
            }
            let start = buffer.startIndex + consumed + 5
            let payload = Data(buffer[start..<(start + length - 1)])
            if kind != .video && payload.count > 32_768 { throw LinkError.message("Control message is too large.") }
            packets.append(Packet(kind, payload))
            consumed += length + 4
        }
        if consumed > 0 { buffer = Data(buffer.dropFirst(consumed)) }
        return packets
    }
}

struct ReceiverHello: Codable {
    var version = 1
    var name: String
    var width: Int
    var height: Int
    func validate() throws {
        guard version == 1 else { throw LinkError.message("Protocol versions differ. Update both apps.") }
        guard (320...8192).contains(width), (320...8192).contains(height), name.count <= 128 else {
            throw LinkError.message("Receiver reported invalid screen dimensions.")
        }
    }
}

struct VideoFormat: Codable {
    var width: Int
    var height: Int
    var sps: Data
    var pps: Data
    func validate() throws {
        guard (320...4096).contains(width), (320...4096).contains(height),
              !sps.isEmpty, !pps.isEmpty, sps.count < 4096, pps.count < 4096 else {
            throw LinkError.message("Invalid video configuration.")
        }
    }
}

enum Quality: String, CaseIterable, Identifiable {
    case compatibility = "Compatibility", balanced = "Balanced", smooth = "Smooth"
    var id: String { rawValue }
    var fps: Int { self == .smooth ? 60 : 30 }
    var longestEdge: Int { self == .compatibility ? 1280 : 1920 }
    var bitrate: Int { self == .compatibility ? 3_000_000 : (self == .smooth ? 12_000_000 : 8_000_000) }
    func dimensions(width: Int, height: Int) -> (Int, Int) {
        let scale = min(1, Double(longestEdge) / Double(max(width, height)))
        return (max(320, Int(Double(width) * scale) / 2 * 2), max(320, Int(Double(height) * scale) / 2 * 2))
    }
}

extension Data {
    mutating func appendUInt32(_ value: UInt32) {
        append(UInt8(truncatingIfNeeded: value >> 24)); append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8)); append(UInt8(truncatingIfNeeded: value))
    }
    func uint32(at offset: Int) -> UInt32 {
        let i = startIndex + offset
        return UInt32(self[i]) << 24 | UInt32(self[i + 1]) << 16 | UInt32(self[i + 2]) << 8 | UInt32(self[i + 3])
    }
    static func pairingKey(_ text: String) throws -> Data {
        let compact = text.filter { !$0.isWhitespace && $0 != "-" }
        guard compact.count == 32, compact.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
            throw LinkError.message("Enter the 32-character pairing key shown on the iPad.")
        }
        var result = Data(); var cursor = compact.startIndex
        while cursor < compact.endIndex {
            let next = compact.index(cursor, offsetBy: 2)
            guard let byte = UInt8(compact[cursor..<next], radix: 16) else { throw LinkError.message("Invalid pairing key.") }
            result.append(byte); cursor = next
        }
        return result
    }
}
