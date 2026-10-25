import XCTest
@testable import SideLinkProtocol

final class WireTests: XCTestCase {
    func testFragmentedAndCoalescedStream() throws {
        let messages = [Packet(.hello, Data("hello".utf8)), Packet(.video, Data(repeating: 0xA5, count: 65_537)), Packet(.ping)]
        let wire = try messages.reduce(into: Data()) { $0.append(try $1.encoded()) }
        // Exercise every header split and a range of realistic TCP chunk sizes.
        for chunkSize in [1, 2, 3, 4, 5, 17, 65_536, wire.count] {
            var parser = PacketParser(); var decoded: [Packet] = []
            for offset in stride(from: 0, to: wire.count, by: chunkSize) {
                decoded += try parser.append(Data(wire[offset..<min(offset + chunkSize, wire.count)]))
            }
            XCTAssertEqual(decoded.map(\.kind), messages.map(\.kind))
            XCTAssertEqual(decoded.map(\.payload), messages.map(\.payload))
        }
    }
    func testRejectsZeroAndOversizedLengthsBeforePayload() {
        for size: UInt32 in [0, UInt32(Packet.maximumSize + 1), UInt32.max] {
            var data = Data(); data.appendUInt32(size)
            var parser = PacketParser()
            XCTAssertThrowsError(try parser.append(data))
        }
    }
    func testRejectsUnknownTypeAndOversizedControlMessage() {
        var parser = PacketParser()
        XCTAssertThrowsError(try parser.append(Data([0, 0, 0, 1, 255])))
        parser = PacketParser()
        XCTAssertThrowsError(try parser.append(try Packet(.hello, Data(repeating: 0, count: 32_769)).encoded()))
    }
    func testIncompletePacketIsRetainedWithoutDelivery() throws {
        var parser = PacketParser()
        let data = try Packet(.video, Data([1, 2, 3])).encoded()
        XCTAssertTrue(try parser.append(Data(data.dropLast())).isEmpty)
        XCTAssertEqual(try parser.append(Data(data.suffix(1))).first?.payload, Data([1, 2, 3]))
    }
    func testPairingCodeAcceptsCaseAndSpacing() throws {
        XCTAssertEqual(try PairingCode.normalized("k7m-4qx"), "K7M4QX")
        XCTAssertEqual(try PairingCode.normalized(" k7 m4 qx "), "K7M4QX")
        XCTAssertEqual(try Data.pairingKey("k7m4qx"), try Data.pairingKey("K7M4QX"))
        XCTAssertEqual(try Data.pairingKey("K7M4QX").count, 32)
        XCTAssertNotEqual(try Data.pairingKey("K7M4QX"), try Data.pairingKey("K7M4QY"))
    }
    func testPairingCodeRejectsOldKeysAndAmbiguousCharacters() {
        for invalid in ["123456", "K7M4Q", "K7M4QXX", "K7M4Q!", "K7M4Q0", "K7M4QI", "K7M4QO", "Ｋ7M4QX", String(repeating: "A", count: 32), ""] {
            XCTAssertThrowsError(try PairingCode.normalized(invalid))
        }
    }
    func testPairingWindowExpiresAndBoundsAttempts() {
        let start = Date(timeIntervalSince1970: 1000)
        var window = PairingWindow(now: start)
        XCTAssertEqual(window.secondsRemaining(now: start), 300)
        for _ in 0..<5 { XCTAssertTrue(window.reserveAttempt(now: start)) }
        XCTAssertFalse(window.reserveAttempt(now: start))
        window = PairingWindow(now: start)
        XCTAssertTrue(window.reserveAttempt(now: start.addingTimeInterval(299)))
        XCTAssertFalse(window.reserveAttempt(now: start.addingTimeInterval(300)))
        XCTAssertEqual(window.secondsRemaining(now: start.addingTimeInterval(400)), 0)
    }
    func testHandshakeVersionAndDimensions() throws {
        var hello = ReceiverHello(name: "Test iPad", width: 2048, height: 1536)
        XCTAssertNoThrow(try hello.validate())
        hello.version = 3; XCTAssertThrowsError(try hello.validate())
        hello.version = 2; hello.width = -1; XCTAssertThrowsError(try hello.validate())
        hello.width = 100_000; XCTAssertThrowsError(try hello.validate())
    }
    func testQualityPreservesAspectAndEvenDimensions() {
        for quality in Quality.allCases {
            for (width, height) in [(2732, 2048), (2048, 2732), (1920, 1080)] {
                let (w, h) = quality.dimensions(width: width, height: height)
                XCTAssertEqual(w % 2, 0); XCTAssertEqual(h % 2, 0)
                XCTAssertLessThanOrEqual(max(w, h), quality.longestEdge)
                XCTAssertEqual(Double(w) / Double(h), Double(width) / Double(height), accuracy: 0.005)
            }
        }
    }
    func testVideoFormatRejectsUnboundedOrMissingParameters() {
        XCTAssertThrowsError(try VideoFormat(width: 1920, height: 1080, sps: Data(), pps: Data([1])).validate())
        XCTAssertThrowsError(try VideoFormat(width: 10_000, height: 1080, sps: Data([1]), pps: Data([1])).validate())
        XCTAssertThrowsError(try VideoFormat(width: 1920, height: 1080, sps: Data(repeating: 1, count: 4096), pps: Data([1])).validate())
    }
}
