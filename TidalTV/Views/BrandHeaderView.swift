import SwiftUI

struct TidalDiamondMark: Shape {
    func path(in rect: CGRect) -> Path {
        // 4 rotated squares: 3 across the top row, 1 centered below the middle diamond.
        let unit = min(rect.width / 3.0, rect.height / 2.0)
        let half = unit / 2.0

        let centers: [CGPoint] = [
            CGPoint(x: half, y: half),
            CGPoint(x: half * 3.0, y: half),
            CGPoint(x: half * 5.0, y: half),
            CGPoint(x: half * 3.0, y: half * 3.0)
        ]

        var path = Path()
        for center in centers {
            path.move(to: CGPoint(x: center.x, y: center.y - half))
            path.addLine(to: CGPoint(x: center.x + half, y: center.y))
            path.addLine(to: CGPoint(x: center.x, y: center.y + half))
            path.addLine(to: CGPoint(x: center.x - half, y: center.y))
            path.closeSubpath()
        }
        return path
    }
}

struct BrandHeaderView: View {
    let track: NowPlayingTrack?

    var body: some View {
        HStack(alignment: .center) {
            sourceBadge
            Spacer()
            deviceBadge
        }
        .padding(.horizontal, 72)
        .padding(.top, 44)
        .oledPixelShift(xAmplitude: 12, yAmplitude: 10, intervalSeconds: 45)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if let track {
            HStack(spacing: 14) {
                if track.isTidal {
                    TidalDiamondMark()
                        .fill(Color.white.opacity(0.68))
                        .frame(width: 30, height: 20)
                }

                Text(track.displayServiceName)
                    .font(.system(size: 22, weight: .medium, design: .default))
                    .tracking(track.isTidal ? 5 : 3)
                    .foregroundColor(.white.opacity(0.68))
            }
            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 2)
        }
    }

    private var deviceBadge: some View {
        Image("LyngdorfLogo")
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: 44)
            .foregroundColor(.white.opacity(0.68))
            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 2)
    }
}
