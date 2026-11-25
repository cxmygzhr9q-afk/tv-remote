import Foundation
import Security

/// One-time pairing on port 6467. The TV shows a 6-character code that the user types in.
final class PairingSession {
    private enum Step { case request, options, configuration, waitingForCode, secret, finished }

    var onNeedCode: (() -> Void)?
    var onSuccess: (() -> Void)?
    var onFailed: ((String) -> Void)?

    private let connection: TLSConnection
    private let identity: SecIdentity
    private var step = Step.request

    init(host: String, identity: SecIdentity) {
        self.identity = identity
        connection = TLSConnection(host: host, port: 6467, identity: identity)
    }

    func start() {
        connection.onReady = { [weak self] in
            self?.connection.send(Self.envelope { w in
                w.message(10) { r in
                    r.string(1, "atvremote")   // service name
                    r.string(2, "iPhone")      // client name shown on the TV
                }
            })
        }
        connection.onMessage = { [weak self] in self?.handle($0) }
        connection.onFailed = { [weak self] reason, _ in
            guard let self, self.step != .finished else { return }
            self.step = .finished
            self.onFailed?(reason)
        }
        connection.start()
    }

    func close() {
        step = .finished
        connection.close()
    }

    /// Returns false if the code doesn't match what the TV is showing.
    func submit(code: String) -> Bool {
        guard let clientKey = ClientIdentity.publicKey(of: identity),
              let serverKey = connection.serverPublicKey,
              let secret = PairingCrypto.secret(code: code, clientKey: clientKey, serverKey: serverKey) else {
            return false
        }
        connection.queue.async {
            self.step = .secret
            self.connection.send(Self.envelope { w in w.message(40) { s in s.bytes(1, secret) } })
        }
        return true
    }

    private func handle(_ m: ProtoMessage) {
        let status = m.int(2) ?? 0
        guard status == 200 else {
            step = .finished
            connection.close()
            onFailed?(status == 402 ? "The TV rejected the code. Try again." : "The TV refused to pair (error \(status)).")
            return
        }
        switch step {
        case .request where m.has(11):
            step = .options
            connection.send(Self.envelope { w in
                w.message(20) { o in
                    o.message(1) { e in e.int(1, 3); e.int(2, 6) }   // hexadecimal, 6 symbols
                    o.int(3, 1)                                      // preferred role: input
                }
            })
        case .options where m.has(20):
            step = .configuration
            connection.send(Self.envelope { w in
                w.message(30) { c in
                    c.message(1) { e in e.int(1, 3); e.int(2, 6) }
                    c.int(2, 1)
                }
            })
        case .configuration where m.has(31):
            step = .waitingForCode
            onNeedCode?()
        case .secret where m.has(41):
            step = .finished
            connection.close()
            onSuccess?()
        default:
            break
        }
    }

    private static func envelope(_ build: (inout ProtoWriter) -> Void) -> Data {
        ProtoWriter.build { w in
            w.int(1, 2)     // protocol version
            w.int(2, 200)   // status OK
            build(&w)
        }
    }
}

/// The remote-control channel on port 6466.
final class RemoteSession {
    var onReady: (() -> Void)?
    var onFailed: ((_ reason: String, _ needsPairing: Bool) -> Void)?

    private let connection: TLSConnection

    /// Counters the TV sends when one of its text boxes is active (needed for direct text input).
    private var imeCounter: Int?
    private var fieldCounter: Int?

    init(host: String, identity: SecIdentity) {
        connection = TLSConnection(host: host, port: 6466, identity: identity)
    }

    func start() {
        connection.onMessage = { [weak self] in self?.handle($0) }
        connection.onFailed = { [weak self] reason, isTLS in self?.onFailed?(reason, isTLS) }
        connection.start()
    }

    func close() { connection.close() }

    // MARK: Keys

    func send(_ key: KeyCode, _ direction: KeyDirection = .tap) {
        send(code: key.rawValue, direction)
    }

    func send(code: Int, _ direction: KeyDirection = .tap) {
        connection.send(ProtoWriter.build { w in
            w.message(10) { k in
                k.int(1, code)
                k.int(2, direction.rawValue)
            }
        })
    }

    func launch(appLink: String) {
        connection.send(ProtoWriter.build { w in
            w.message(90) { a in a.string(1, appLink) }
        })
    }

    // MARK: Typing

    func deleteCharacters(_ count: Int) {
        guard count > 0 else { return }
        for _ in 0..<count { send(.delete) }
    }

    func type(_ text: String) {
        guard !text.isEmpty else { return }
        connection.queue.async {
            if let ime = self.imeCounter, let field = self.fieldCounter {
                self.sendIMEText(text, ime: ime, field: field)
                return
            }
            // No text channel yet: type it as key presses.
            for char in text {
                if let code = KeyCode.code(for: char) {
                    self.send(code: code)
                } else {
                    self.sendIMEText(String(char), ime: 0, field: 0)
                }
            }
        }
    }

    private func sendIMEText(_ text: String, ime: Int, field: Int) {
        let position = max(text.count - 1, 0)
        connection.send(ProtoWriter.build { w in
            w.message(21) { b in
                b.int(1, ime)
                b.int(2, field)
                b.message(3) { e in
                    e.int(1, 1)
                    e.message(2) { o in
                        o.int(1, position)
                        o.int(2, position)
                        o.string(3, text)
                    }
                }
            }
        })
    }

    // MARK: Incoming

    private func handle(_ m: ProtoMessage) {
        if m.has(1) { // remote_configure from TV -> answer with ours
            connection.send(ProtoWriter.build { w in
                w.message(1) { c in
                    c.int(1, 622)   // features: ping, keys, text input, power, volume, app links
                    c.message(2) { d in
                        d.string(1, "iPhone")
                        d.string(2, "Apple")
                        d.int(3, 1)
                        d.string(4, "1")
                        d.string(5, "atvremote")
                        d.string(6, "1.0.0")
                    }
                }
            })
        }
        if m.has(2) { // remote_set_active
            connection.send(ProtoWriter.build { w in w.message(2) { a in a.int(1, 622) } })
            onReady?()
        }
        if let edit = m.message(21) { // the TV's text box state
            imeCounter = edit.int(1) ?? imeCounter ?? 0
            fieldCounter = edit.int(2) ?? fieldCounter ?? 0
        }
        if let ping = m.message(8) { // keep-alive ping
            let value = ping.int(1) ?? 0
            connection.send(ProtoWriter.build { w in w.message(9) { p in p.int(1, value) } })
        }
    }
}
