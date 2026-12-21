import SwiftUI

@main
struct TidalTVApp: App {
    @StateObject private var viewModel = NowPlayingViewModel()

    var body: some Scene {
        WindowGroup {
            NowPlayingView(viewModel: viewModel)
                .onAppear {
                    viewModel.startPolling()
                }
                .onDisappear {
                    viewModel.stopPolling()
                }
        }
    }
}
