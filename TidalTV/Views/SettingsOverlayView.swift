import SwiftUI

struct SettingsOverlayView: View {
    @ObservedObject var viewModel: NowPlayingViewModel
    @Binding var isPresented: Bool
    @State private var hostDraft: String = ""

    var body: some View {
        ZStack {
            Color(red: 0.07, green: 0.07, blue: 0.09)
                .ignoresSafeArea()

            VStack(spacing: 36) {
                VStack(spacing: 8) {
                    Text("Lyngdorf TDAI-1120 Settings")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundColor(.white)

                    HStack(spacing: 10) {
                        Circle()
                            .fill(viewModel.isConnected ? Color.green : Color.orange)
                            .frame(width: 12, height: 12)

                        Text(viewModel.isConnected ? "Connected to \(viewModel.host)" : "Not connected to \(viewModel.host)")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("Amplifier IP Address or Hostname")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))

                    TextField("192.168.178.103", text: $hostDraft)
                        .frame(width: 560)
                        .autocorrectionDisabled(true)
                }

                if let lastError = viewModel.lastError, !viewModel.isConnected {
                    Text(lastError)
                        .font(.system(size: 20))
                        .foregroundColor(.orange.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 640)
                }

                HStack(spacing: 28) {
                    Button("Save & Reconnect") {
                        viewModel.updateHost(hostDraft)
                        isPresented = false
                    }

                    Button("Close") {
                        isPresented = false
                    }
                }
            }
            .padding(60)
        }
        .onAppear {
            hostDraft = viewModel.host
        }
    }
}
