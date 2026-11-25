import SwiftUI

/// One-time pairing with your TV.
struct SetupView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""

    var body: some View {
        NavigationStack {
            Form {
                if let error = model.setupError {
                    Section { Text(error).foregroundStyle(.red) }
                }

                switch model.pairState {
                case .idle:
                    Section {
                        Button("Start pairing") {
                            code = ""
                            model.startPairing()
                        }
                    } header: {
                        Text("Pair with My TCL TV (\(model.tvHost))")
                    } footer: {
                        Text("Turn the TV on and make sure your iPhone is on the same Wi-Fi. A 6-character code will appear on the TV. If iOS asks to find devices on your local network, tap Allow.")
                    }
                case .connecting:
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Connecting… a code will appear on your TV.")
                        }
                        Button("Cancel", role: .cancel) { model.cancelPairing() }
                    }
                case .enterCode, .verifying:
                    codeEntry
                case .failed(let reason):
                    Section {
                        Text(reason).foregroundStyle(.red)
                        Button("Try again") {
                            code = ""
                            model.startPairing()
                        }
                    } footer: {
                        Text("If the TV can't be reached, check that it's on. If its address changed, long-press \"My TCL TV\" at the top of the remote to update it.")
                    }
                }
            }
            .navigationTitle("Pair TV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.isPaired {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            model.cancelPairing()
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var codeEntry: some View {
        Section {
            TextField("ABC123", text: $code)
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .onChange(of: code) { _, new in
                    let cleaned = String(new.uppercased().filter { $0.isHexDigit }.prefix(6))
                    if cleaned != new { code = cleaned }
                }
            if let err = model.codeError {
                Text(err).font(.footnote).foregroundStyle(.red)
            }
            Button {
                model.submitCode(code)
            } label: {
                HStack {
                    Text("Pair")
                    if model.pairState == .verifying { Spacer(); ProgressView() }
                }
            }
            .disabled(code.count != 6 || model.pairState == .verifying)
            Button("Cancel", role: .cancel) {
                code = ""
                model.cancelPairing()
            }
        } header: {
            Text("Enter the code shown on your TV")
        }
    }
}
