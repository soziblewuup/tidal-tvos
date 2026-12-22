import SwiftUI

struct IdleView: View {
    let host: String
    let isConnected: Bool
    let lastError: String?

    var body: some View {
        ZStack {
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.11, green: 0.11, blue: 0.13),
                    Color(red: 0.04, green: 0.04, blue: 0.05)
                ]),
                center: .center,
                startRadius: 80,
                endRadius: 960
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 18) {
                    Image("LyngdorfLogo")
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 92)
                        .foregroundColor(.white.opacity(0.72))

                    Text("TDAI-1120")
                        .font(.system(size: 20, weight: .regular, design: .default))
                        .tracking(6)
                        .foregroundColor(.white.opacity(0.42))
                }
                .oledPixelShift(xAmplitude: 16, yAmplitude: 12, intervalSeconds: 45)

                Rectangle()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 80, height: 1)
                    .padding(.vertical, 8)

                if isConnected {
                    Text("Waiting for playback...")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundColor(.white.opacity(0.6))
                } else {
                    VStack(spacing: 10) {
                        Text("Connecting to \(host)...")
                            .font(.system(size: 26, weight: .regular))
                            .foregroundColor(.white.opacity(0.65))

                        if let lastError, !lastError.isEmpty {
                            Text(lastError)
                                .font(.system(size: 18, weight: .regular))
                                .foregroundColor(.white.opacity(0.4))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 720)
                        }
                    }
                }

                Spacer()

                Text("Press Select for Settings")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundColor(.white.opacity(0.28))
                    .padding(.bottom, 48)
            }
            .padding(.horizontal, 80)
        }
    }
}
