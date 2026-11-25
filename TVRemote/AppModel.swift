import SwiftUI
import UIKit
import Security

final class AppModel: ObservableObject {
    /// Your TV. Can be changed in the app by long-pressing the TV name at the top.
    static let defaultHost = "192.168.100.254"

    enum Status: Equatable {
        case connecting
        case connected
        case disconnected(String)
        case needsPairing(String)
    }

    enum PairState: Equatable {
        case idle
        case connecting
        case enterCode
        case verifying
        case failed(String)
    }

    @Published var status: Status = .connecting
    @Published private(set) var tvHost: String
    @Published private(set) var isPaired: Bool
    @Published var showSetup = false
    @Published var showNumbers = false
    @Published var showKeyboard = false
    @Published var pairState: PairState = .idle
    @Published var codeError: String?
    @Published var setupError: String?

    private var identity: SecIdentity?
    private var remote: RemoteSession?
    private var pairing: PairingSession?

    // Haptics: a crisp click per press, a firm thump when a hold becomes a long press,
    // and light ticks while a held button repeats.
    private let clickHaptic = UIImpactFeedbackGenerator(style: .rigid)
    private let holdHaptic = UIImpactFeedbackGenerator(style: .heavy)
    private let tickHaptic = UISelectionFeedbackGenerator()

    init() {
        tvHost = UserDefaults.standard.string(forKey: "tvHost") ?? Self.defaultHost
        isPaired = UserDefaults.standard.bool(forKey: "paired")
        do {
            identity = try ClientIdentity.load()
        } catch {
            setupError = "Couldn't load the app's certificate (client.p12). Rebuild the app in Xcode."
        }
        clickHaptic.prepare()
        if isPaired {
            connect()
        } else {
            status = .needsPairing("Pair this iPhone with your TV to start.")
            showSetup = true
        }
    }

    // MARK: Connection

    func connect() {
        guard let identity else { return }
        remote?.close()
        status = .connecting
        let session = RemoteSession(host: tvHost, identity: identity)
        session.onReady = { [weak self, weak session] in
            DispatchQueue.main.async {
                guard let self, self.remote === session else { return }
                self.status = .connected
            }
        }
        session.onFailed = { [weak self, weak session] reason, needsPairing in
            DispatchQueue.main.async {
                guard let self, self.remote === session else { return }
                self.remote = nil
                self.status = needsPairing ? .needsPairing(reason) : .disconnected(reason)
            }
        }
        remote = session
        session.start()
    }

    func disconnect() {
        remote?.close()
        remote = nil
        status = .disconnected("Paused")
    }

    func setAddress(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != tvHost else { return }
        tvHost = trimmed
        UserDefaults.standard.set(trimmed, forKey: "tvHost")
        if isPaired { connect() }
    }

    /// Returns the live session, or starts reconnecting and returns nil.
    private func liveRemote() -> RemoteSession? {
        if status == .connected, let remote { return remote }
        if status != .connecting && isPaired { connect() }
        return nil
    }

    // MARK: Buttons

    /// Finger down on a normal button: the key goes down on the TV, like a real remote.
    func keyDown(_ key: KeyCode) {
        clickHaptic.impactOccurred()
        clickHaptic.prepare()
        liveRemote()?.send(key, .down)
    }

    /// Finger lifted: the key comes up. The TV decides if it was a tap or a long press.
    func keyUp(_ key: KeyCode) {
        guard status == .connected else { return }
        remote?.send(key, .up)
    }

    /// The finger has been held long enough to count as a long press.
    func longPressReached() {
        holdHaptic.impactOccurred()
    }

    /// Volume, channel and arrows: one step per tap, repeating while held.
    func step(_ key: KeyCode, repeating: Bool = false) {
        if repeating {
            tickHaptic.selectionChanged()
        } else {
            clickHaptic.impactOccurred()
            clickHaptic.prepare()
        }
        liveRemote()?.send(key, .tap)
    }

    func open(_ app: TVApp) {
        clickHaptic.impactOccurred()
        liveRemote()?.launch(appLink: app.link)
    }

    // MARK: Typing

    func typeChange(from old: String, to new: String) {
        guard let remote = liveRemote() else { return }
        let oldChars = Array(old), newChars = Array(new)
        var common = 0
        while common < oldChars.count && common < newChars.count && oldChars[common] == newChars[common] {
            common += 1
        }
        let deletes = oldChars.count - common
        let inserted = String(newChars[common...])
        if deletes > 0 || !inserted.isEmpty { tickHaptic.selectionChanged() }
        remote.deleteCharacters(deletes)
        remote.type(inserted)
    }

    func typeDelete() {
        tickHaptic.selectionChanged()
        liveRemote()?.send(.delete)
    }

    func typeEnter() {
        clickHaptic.impactOccurred()
        liveRemote()?.send(.enter)
    }

    // MARK: Pairing

    func startPairing() {
        guard let identity else { return }
        pairing?.close()
        remote?.close()
        remote = nil
        codeError = nil
        pairState = .connecting
        let session = PairingSession(host: tvHost, identity: identity)
        session.onNeedCode = { [weak self] in
            DispatchQueue.main.async { self?.pairState = .enterCode }
        }
        session.onSuccess = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPaired = true
                UserDefaults.standard.set(true, forKey: "paired")
                self.pairState = .idle
                self.pairing = nil
                self.showSetup = false
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.connect()
            }
        }
        session.onFailed = { [weak self] reason in
            DispatchQueue.main.async {
                self?.pairState = .failed(reason)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
        pairing = session
        session.start()
    }

    func submitCode(_ code: String) {
        guard let pairing else { return }
        if pairing.submit(code: code) {
            codeError = nil
            pairState = .verifying
        } else {
            codeError = "That code doesn't match. Check the TV and try again."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    func cancelPairing() {
        pairing?.close()
        pairing = nil
        pairState = .idle
        codeError = nil
        if isPaired && status != .connected { connect() }
    }
}
