import SwiftUI
import UIKit

struct NoChromeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

struct NowPlayingView: View {
    @ObservedObject var viewModel: NowPlayingViewModel
    @State private var showSettings = false

    var body: some View {
        ZStack {
            if let track = viewModel.currentTrack {
                activePlaybackView(track: track)
                    .transition(.opacity)
            } else {
                IdleView(
                    host: viewModel.host,
                    isConnected: viewModel.isConnected,
                    lastError: viewModel.lastError
                )
                .transition(.opacity)
            }

            // Invisible focusable trigger so pressing Select on the Siri Remote opens Settings
            // without displaying any UI chrome over the artwork.
            Button(action: { showSettings = true }) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(NoChromeButtonStyle())
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: viewModel.currentTrack != nil)
        .sheet(isPresented: $showSettings) {
            SettingsOverlayView(viewModel: viewModel, isPresented: $showSettings)
        }
    }

    @ViewBuilder
    private func activePlaybackView(track: NowPlayingTrack) -> some View {
        GeometryReader { geometry in
            let artworkSize = min(geometry.size.height * 0.60, 650)

            ZStack {
                blurredBackdrop(size: geometry.size)

                VStack(spacing: 0) {
                    BrandHeaderView(track: track)

                    Spacer()

                    VStack(spacing: 0) {
                        framedArtwork(size: artworkSize)

                        VStack(spacing: 10) {
                            Text(track.title.isEmpty ? "Unknown Track" : track.title)
                                .font(.system(size: 40, weight: .semibold, design: .default))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                                .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: 3)

                            if !track.subtitle.isEmpty {
                                Text(track.subtitle)
                                    .font(.system(size: 25, weight: .regular, design: .default))
                                    .foregroundColor(.white.opacity(0.78))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .shadow(color: .black.opacity(0.5), radius: 8, x: 0, y: 2)
                            }

                            audioMetaRow(track: track)

                            if viewModel.playbackState == .paused {
                                Text("PAUSED")
                                    .font(.system(size: 15, weight: .semibold, design: .default))
                                    .tracking(4)
                                    .foregroundColor(.white.opacity(0.85))
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 6)
                                    .background(Color.black.opacity(0.45))
                                    .clipShape(Capsule())
                                    .padding(.top, 8)
                            }
                        }
                        .frame(maxWidth: min(geometry.size.width * 0.72, 1300))
                        .padding(.top, 28)
                        .oledPixelShift(xAmplitude: 10, yAmplitude: 8, intervalSeconds: 60)
                    }

                    Spacer()
                    Spacer()
                        .frame(height: 16)
                }
            }
        }
    }

    @ViewBuilder
    private func blurredBackdrop(size: CGSize) -> some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.07)

            if let image = viewModel.artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(1.18)
                    .blur(radius: 65, opaque: true)
                    .saturation(1.15)
                    .clipped()
                    .transition(.opacity)
                    .id(image)
            }

            // Atmospheric dark scrim + subtle vertical vignette for crisp text readability
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: Color.black.opacity(0.48), location: 0.0),
                    .init(color: Color.black.opacity(0.28), location: 0.45),
                    .init(color: Color.black.opacity(0.62), location: 1.0)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func framedArtwork(size: CGFloat) -> some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06)

            if let image = viewModel.artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
                    .transition(.opacity)
                    .id(image)
            } else {
                Image("LyngdorfLogo")
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 76)
                    .foregroundColor(.white.opacity(0.28))
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .overlay(
            Rectangle()
                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.62), radius: 50, x: 0, y: 26)
    }

    @ViewBuilder
    private func audioMetaRow(track: NowPlayingTrack) -> some View {
        let qualityText = track.audioQuality?.displayText
        let volumeText = viewModel.formattedVolume

        if qualityText != nil || volumeText != nil {
            HStack(spacing: 14) {
                if let qualityText, let quality = track.audioQuality {
                    Text(qualityText)
                        .font(.system(size: 19, weight: .semibold, design: .default))
                        .tracking(1.2)
                        .foregroundColor(qualityColor(for: quality.tier))
                }

                if qualityText != nil && volumeText != nil {
                    Text("·")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white.opacity(0.35))
                }

                if let volumeText {
                    HStack(spacing: 7) {
                        Image(systemName: viewModel.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 16, weight: .medium))
                        Text(volumeText)
                            .font(.system(size: 19, weight: .medium, design: .default))
                            .monospacedDigit()
                    }
                    .foregroundColor(viewModel.isMuted ? Color.orange.opacity(0.85) : Color.white.opacity(0.72))
                }
            }
            .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 2)
            .padding(.top, 8)
        }
    }

    private func qualityColor(for tier: AudioQualityTier) -> Color {
        switch tier {
        case .hiRes:
            // TIDAL MAX gold
            return Color(red: 0.92, green: 0.73, blue: 0.24).opacity(0.90)
        case .lossless:
            // TIDAL HIGH teal/cyan
            return Color(red: 0.16, green: 0.80, blue: 0.72).opacity(0.90)
        case .standard:
            return Color.white.opacity(0.68)
        }
    }
}
