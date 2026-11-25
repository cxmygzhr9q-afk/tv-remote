import SwiftUI

@main
struct TVRemoteApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RemoteView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                if model.isPaired && model.status != .connected && model.status != .connecting {
                    model.connect()
                }
            case .background:
                if model.isPaired { model.disconnect() }
            default:
                break
            }
        }
    }
}
