import Foundation
import Network
import Security

/// A TLS socket to the TV that sends/receives length-prefixed (varint) protobuf messages.
/// It presents our client certificate and accepts the TV's self-signed certificate,
/// remembering the TV's public key (needed to compute the pairing secret).
final class TLSConnection {
    private final class KeyBox { var key: Data? }

    let queue: DispatchQueue
    private let connection: NWConnection
    private let serverKeyBox: KeyBox
    private var buffer = [UInt8]()
    private var isClosed = false
    private var didBecomeReady = false

    var onReady: (() -> Void)?
    var onMessage: ((ProtoMessage) -> Void)?
    /// Called once when the connection fails or the TV closes it. `isTLSError` hints that the TV rejected our certificate.
    var onFailed: ((_ reason: String, _ isTLSError: Bool) -> Void)?

    var serverPublicKey: Data? { serverKeyBox.key }

    init(host: String, port: UInt16, identity: SecIdentity) {
        let tls = NWProtocolTLS.Options()
        let sec = tls.securityProtocolOptions
        if let secIdentity = sec_identity_create(identity) {
            sec_protocol_options_set_local_identity(sec, secIdentity)
        }
        let queue = DispatchQueue(label: "tvremote.tls")
        let box = KeyBox()
        self.queue = queue
        self.serverKeyBox = box
        sec_protocol_options_set_verify_block(sec, { _, trust, complete in
            let secTrust = sec_trust_copy_ref(trust).takeRetainedValue()
            if let chain = SecTrustCopyCertificateChain(secTrust) as? [SecCertificate],
               let leaf = chain.first,
               let key = SecCertificateCopyKey(leaf),
               let data = SecKeyCopyExternalRepresentation(key, nil) as Data? {
                box.key = data
            }
            complete(true) // the TV uses a self-signed cert
        }, queue)

        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 6
        tcp.enableKeepalive = true
        tcp.noDelay = true

        let params = NWParameters(tls: tls, tcp: tcp)
        connection = NWConnection(host: NWEndpoint.Host(host),
                                  port: NWEndpoint.Port(rawValue: port)!,
                                  using: params)
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.didBecomeReady = true
                self.onReady?()
                self.receive()
            case .waiting(let error):
                self.fail(error)
            case .failed(let error):
                self.fail(error)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    func send(_ message: Data) {
        var w = ProtoWriter()
        w.varint(UInt64(message.count))
        connection.send(content: w.data + message, completion: .contentProcessed { _ in })
    }

    func close() {
        queue.async {
            self.isClosed = true
            self.connection.cancel()
        }
    }

    private func fail(_ error: NWError?) {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
        var isTLS = false
        if let error, case .tls = error { isTLS = true }
        let reason: String
        if isTLS {
            reason = "The TV didn't accept this phone. Try pairing again."
        } else if didBecomeReady {
            reason = "Connection to the TV was lost."
        } else {
            reason = "Can't reach the TV. Make sure it's on and on the same Wi-Fi."
        }
        onFailed?(reason, isTLS)
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(contentsOf: data)
                self.drain()
            }
            if let error {
                self.fail(error)
            } else if isComplete {
                self.fail(nil)
            } else {
                self.receive()
            }
        }
    }

    private func drain() {
        while true {
            var i = 0
            guard let len = readVarint(buffer, &i) else { return }
            let end = i + Int(len)
            guard buffer.count >= end else { return }
            let body = Data(buffer[i..<end])
            buffer.removeFirst(end)
            if let msg = ProtoMessage(body) {
                onMessage?(msg)
            }
        }
    }
}
