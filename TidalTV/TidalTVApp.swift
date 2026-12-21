import SwiftUI

@main
struct TidalTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel = NowPlayingViewModel()

    var body: some Scene {
        WindowGroup {
            NowPlayingView(viewModel: viewModel)
                .onAppear {
                    viewModel.startListening()
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        viewModel.startListening()
                    case .background:
                        viewModel.stopListening()
                    default:
                        break
                    }
                }
        }
    }
}
