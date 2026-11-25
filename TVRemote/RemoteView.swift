import SwiftUI
import UIKit

struct RemoteView: View {
    @EnvironmentObject var model: AppModel
    @State private var showAddress = false
    @State private var addressText = ""

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.11), Color(white: 0.04)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            GeometryReader { geo in
                VStack(spacing: 16) {
                    header
                    if let banner = bannerText {
                        StatusBanner(text: banner.text, showPair: banner.pair)
                    }

                    HStack {
                        KeyButton(key: .power, icon: "power", tint: Color(red: 0.8, green: 0.2, blue: 0.2))
                        Spacer()
                        KeyButton(key: .input, icon: "rectangle.portrait.and.arrow.right")
                        Spacer()
                        KeyButton(key: .settings, icon: "gearshape")
                    }
                    .padding(.horizontal, 12)

                    DPad()

                    HStack {
                        KeyButton(key: .back, icon: "arrow.uturn.backward")
                        Spacer()
                        KeyButton(key: .home, icon: "house.fill")
                        Spacer()
                        KeyButton(key: .mute, icon: "speaker.slash.fill")
                    }
                    .padding(.horizontal, 12)

                    HStack(alignment: .center) {
                        Rocker(label: "VOL", up: .volumeUp, down: .volumeDown, upIcon: "plus", downIcon: "minus")
                        Spacer()
                        VStack(spacing: 10) {
                            KeyButton(key: .rewind, icon: "backward.fill", size: 44)
                            KeyButton(key: .playPause, icon: "playpause.fill", size: 44)
                            KeyButton(key: .fastForward, icon: "forward.fill", size: 44)
                        }
                        Spacer()
                        Rocker(label: "CH", up: .channelUp, down: .channelDown, upIcon: "chevron.up", downIcon: "chevron.down")
                    }
                    .padding(.horizontal, 12)

                    HStack(spacing: 10) {
                        PillButton(title: "123", icon: "circle.grid.3x3.fill") { model.showNumbers = true }
                        PillButton(title: "Type", icon: "keyboard") { model.showKeyboard = true }
                    }

                    HStack(spacing: 10) {
                        ForEach(TVApp.all) { app in
                            Button { model.open(app) } label: {
                                Text(app.name)
                                    .font(.system(size: 14, weight: .bold))
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(Color(red: app.color.0, green: app.color.1, blue: app.color.2),
                                                in: RoundedRectangle(cornerRadius: 11))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .frame(width: geo.size.width)
                // Shrink slightly on small iPhones so the whole remote fits without scrolling.
                .scaleEffect(min(1, geo.size.height / (bannerText == nil ? 750 : 810)), anchor: .top)
            }
        }
        .sheet(isPresented: $model.showSetup) {
            SetupView()
                .environmentObject(model)
                .interactiveDismissDisabled(!model.isPaired)
        }
        .sheet(isPresented: $model.showNumbers) {
            NumberPadView()
                .environmentObject(model)
                .presentationDetents([.height(400)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(white: 0.09))
        }
        .sheet(isPresented: $model.showKeyboard) {
            TypingView()
                .environmentObject(model)
                .presentationDetents([.height(210)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Color(white: 0.09))
        }
        .alert("TV address", isPresented: $showAddress) {
            TextField(AppModel.defaultHost, text: $addressText)
                .keyboardType(.decimalPad)
            Button("Save") { model.setAddress(addressText) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only change this if your TV's IP address has changed.")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle().fill(statusColor).frame(width: 9, height: 9)
            Text("My TCL TV").font(.headline)
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .frame(height: 36)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 1.2) {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            addressText = model.tvHost
            showAddress = true
        }
    }

    private var statusColor: Color {
        switch model.status {
        case .connected: return .green
        case .connecting: return .yellow
        default: return .red
        }
    }

    private var bannerText: (text: String, pair: Bool)? {
        switch model.status {
        case .disconnected(let reason): return (reason, false)
        case .needsPairing(let reason): return (reason, true)
        default: return nil
        }
    }
}

struct StatusBanner: View {
    @EnvironmentObject var model: AppModel
    let text: String
    let showPair: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.footnote).foregroundStyle(.secondary)
            Spacer()
            if model.isPaired {
                Button("Retry") { model.connect() }.font(.footnote.bold())
            }
            if showPair {
                Button("Pair") { model.showSetup = true }.font(.footnote.bold())
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Press handling

/// Real-remote behaviour.
/// - Normal buttons: key goes down when your finger touches, up when it lifts, so holding
///   a button is a real long press on the TV. A firm buzz tells you a hold has become a long press.
/// - Repeating buttons (volume, channel, arrows): one step on touch, then keeps stepping while held.
struct RemotePress: ViewModifier {
    @EnvironmentObject var model: AppModel
    let key: KeyCode
    let repeats: Bool

    @State private var pressed = false
    @State private var timer: Timer?

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed ? 0.9 : 1)
            .brightness(pressed ? 0.15 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        if repeats {
                            model.step(key)
                            timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { _ in
                                timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { _ in
                                    model.step(key, repeating: true)
                                }
                            }
                        } else {
                            model.keyDown(key)
                            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { _ in
                                model.longPressReached()
                            }
                        }
                    }
                    .onEnded { _ in release() }
            )
            .onDisappear { release() }
    }

    private func release() {
        guard pressed else { return }
        pressed = false
        timer?.invalidate()
        timer = nil
        if !repeats { model.keyUp(key) }
    }
}

extension View {
    func remotePress(_ key: KeyCode, repeats: Bool = false) -> some View {
        modifier(RemotePress(key: key, repeats: repeats))
    }
}

// MARK: - Buttons

struct KeyButton: View {
    let key: KeyCode
    let icon: String
    var size: CGFloat = 60
    var tint: Color = Color.white.opacity(0.1)

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.36, weight: .semibold))
            .frame(width: size, height: size)
            .background(tint, in: Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.06)))
            .remotePress(key)
    }
}

struct PillButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Color.white.opacity(0.1), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.06)))
                .foregroundStyle(.white)
        }
    }
}

struct Rocker: View {
    let label: String
    let up: KeyCode
    let down: KeyCode
    let upIcon: String
    let downIcon: String

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: upIcon)
                .font(.system(size: 20, weight: .bold))
                .frame(width: 64, height: 60)
                .remotePress(up, repeats: true)
            Text(label)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.secondary)
            Image(systemName: downIcon)
                .font(.system(size: 20, weight: .bold))
                .frame(width: 64, height: 60)
                .remotePress(down, repeats: true)
        }
        .background(Color.white.opacity(0.1), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.06)))
    }
}

struct DPad: View {
    private let diameter: CGFloat = 224

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.09))
                .overlay(Circle().stroke(Color.white.opacity(0.06)))

            arrow("chevron.up", .up).offset(y: -diameter * 0.36)
            arrow("chevron.down", .down).offset(y: diameter * 0.36)
            arrow("chevron.left", .left).offset(x: -diameter * 0.36)
            arrow("chevron.right", .right).offset(x: diameter * 0.36)

            Text("OK")
                .font(.system(size: 20, weight: .bold))
                .frame(width: 90, height: 90)
                .background(Color.white.opacity(0.16), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.1)))
                .remotePress(.ok)
        }
        .frame(width: diameter, height: diameter)
    }

    private func arrow(_ icon: String, _ key: KeyCode) -> some View {
        Image(systemName: icon)
            .font(.system(size: 22, weight: .bold))
            .frame(width: 62, height: 62)
            .remotePress(key, repeats: true)
    }
}

// MARK: - Number pad

struct NumberPadView: View {
    @EnvironmentObject var model: AppModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Numbers").font(.headline)
                Spacer()
                CloseButton { model.showNumbers = false }
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(1...9, id: \.self) { n in
                    NumberKey(label: "\(n)", key: KeyCode.digits[n])
                }
                NumberKey(label: "Guide", key: .guide, small: true)
                NumberKey(label: "0", key: .num0)
                NumberKey(label: "Info", key: .info, small: true)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .foregroundStyle(.white)
    }
}

struct NumberKey: View {
    let label: String
    let key: KeyCode
    var small = false

    var body: some View {
        Text(label)
            .font(.system(size: small ? 15 : 26, weight: small ? .semibold : .medium, design: .rounded))
            .foregroundStyle(small ? .secondary : .primary)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.06)))
            .remotePress(key)
    }
}

struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.1), in: Circle())
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Typing

struct TypingView: View {
    @EnvironmentObject var model: AppModel
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Type on TV").font(.headline)
                Spacer()
                CloseButton { model.showKeyboard = false }
            }
            TextField("Search or type", text: $text)
                .font(.system(size: 17))
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor.opacity(0.7)))
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit {
                    model.typeEnter()
                    focused = true
                }
                .onChange(of: text) { old, new in
                    model.typeChange(from: old, to: new)
                }
            Text("Select a search box on the TV first. Letters appear as you type.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                PillButton(title: "Delete", icon: "delete.left") {
                    if text.isEmpty { model.typeDelete() } else { text.removeLast() }
                }
                PillButton(title: "Clear", icon: "xmark.circle") { text = "" }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .foregroundStyle(.white)
        .onAppear { focused = true }
    }
}
