import Foundation
import Network
import Security
import Darwin
let key = try Data.pairingKey("K7M4QX")
print("KDF=" + key.map { String(format:"%02x",$0) }.joined())
let serverMode = CommandLine.arguments.contains("server")
let testPort = NWEndpoint.Port(rawValue:UInt16(CommandLine.arguments.last ?? "") ?? 9847)!
let done = DispatchSemaphore(value:0)
var result = false
var peer: SecureConnection?
var listener: NWListener?
let payload = Data((0..<100000).map { UInt8(truncatingIfNeeded:$0) })
func configure(_ connection: NWConnection) {
    let link = SecureConnection(connection); peer = link
    link.onReady = {
        guard let metadata = connection.metadata(definition:NWProtocolTLS.definition) as? NWProtocolTLS.Metadata,
              sec_protocol_metadata_get_negotiated_tls_ciphersuite(metadata.securityProtocolMetadata).rawValue == 0xCCAC else { done.signal();return }
        if serverMode { link.send(try! Packet(.hello,json:ReceiverHello(name:"Swift receiver",width:1280,height:720))) }
    }
    link.onPacket = { packet in
        if serverMode {
            if packet.kind == .stop { result = true;done.signal() }
            else { link.send(packet) }
        } else if packet.kind == .hello {
            do { try JSONDecoder().decode(ReceiverHello.self,from:packet.payload).validate();link.send(Packet(.video,payload)) }
            catch { done.signal() }
        } else if packet.kind == .video {
            result = packet.payload == payload;link.send(Packet(.stop)) { _ in done.signal() }
        }
    }
    link.onClose = { reason in print(reason);done.signal() }
    link.start()
}
if serverMode {
    let parameters = LinkSecurity.parameters(key:key);parameters.allowLocalEndpointReuse = true;parameters.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:testPort)
    listener = try NWListener(using:parameters)
    listener!.newConnectionHandler = configure
    listener!.stateUpdateHandler = { state in if case .ready = state {print("READY");fflush(stdout)};if case .failed(let error) = state {print("Listener failed: \(error)");done.signal()};if case .waiting(let error) = state {print("Listener waiting: \(error)");done.signal()} }
    listener!.start(queue:DispatchQueue(label:"interop"))
} else { configure(NWConnection(host:"127.0.0.1",port:testPort,using:LinkSecurity.parameters(key:key))) }
if done.wait(timeout:.now()+20) != .success || !result { print("FAIL Swift interop");exit(1) }
print("PASS Swift ECDHE-PSK and 100 KB frame exchange")
peer?.cancel();listener?.cancel()
