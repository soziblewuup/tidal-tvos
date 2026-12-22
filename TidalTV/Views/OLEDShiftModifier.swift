import SwiftUI

/// Periodically eases content across whole-pixel offsets on a slow orbital path
/// to reduce OLED burn-in risk without visible movement or continuous subpixel shimmer.
struct OLEDShiftModifier: ViewModifier {
    let xAmplitude: CGFloat
    let yAmplitude: CGFloat
    let intervalSeconds: UInt64
    let stepCount: Int

    @State private var offset: CGSize = .zero

    func body(content: Content) -> some View {
        content
            .offset(offset)
            .task {
                var step = 0
                let totalSteps = max(stepCount, 1)
                let sleepDuration = intervalSeconds * 1_000_000_000

                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: sleepDuration)
                    guard !Task.isCancelled else { return }

                    step = (step + 1) % totalSteps
                    let angle = (Double(step) / Double(totalSteps)) * 2.0 * .pi
                    let nextOffset = CGSize(
                        width: (cos(angle) * Double(xAmplitude)).rounded(),
                        height: (sin(angle) * Double(yAmplitude)).rounded()
                    )

                    await MainActor.run {
                        withAnimation(.easeInOut(duration: 2.0)) {
                            offset = nextOffset
                        }
                    }
                }
            }
    }
}

extension View {
    func oledPixelShift(
        xAmplitude: CGFloat = 12,
        yAmplitude: CGFloat = 10,
        intervalSeconds: UInt64 = 45,
        stepCount: Int = 24
    ) -> some View {
        modifier(
            OLEDShiftModifier(
                xAmplitude: xAmplitude,
                yAmplitude: yAmplitude,
                intervalSeconds: intervalSeconds,
                stepCount: stepCount
            )
        )
    }
}
