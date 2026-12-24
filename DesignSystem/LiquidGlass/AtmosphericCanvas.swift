import SwiftUI

public struct AtmosphericCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let maxDimension = max(size.width, size.height, 1)

            ZStack {
                baseGradient

                if !reduceTransparency {
                    refractionOrbs(size: size, maxDimension: maxDimension)
                }

                vignetteOverlay(maxDimension: maxDimension)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .drawingGroup(opaque: true)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var baseGradient: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [
                    Color(red: 0x0B / 255.0, green: 0x10 / 255.0, blue: 0x18 / 255.0),
                    Color(red: 0x0F / 255.0, green: 0x16 / 255.0, blue: 0x22 / 255.0),
                    Color(red: 0x13 / 255.0, green: 0x1C / 255.0, blue: 0x2B / 255.0)
                ]
                : [
                    Color(red: 0xF2 / 255.0, green: 0xF5 / 255.0, blue: 0xFA / 255.0),
                    Color(red: 0xEC / 255.0, green: 0xF2 / 255.0, blue: 0xF9 / 255.0),
                    Color(red: 0xE7 / 255.0, green: 0xEE / 255.0, blue: 0xF7 / 255.0)
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    @ViewBuilder
    private func refractionOrbs(size: CGSize, maxDimension: CGFloat) -> some View {
        if colorScheme == .dark {
            RadialGradient(
                colors: [
                    Color(red: 0.14, green: 0.72, blue: 0.90).opacity(0.22),
                    Color(red: 0.14, green: 0.72, blue: 0.90).opacity(0.06),
                    .clear
                ],
                center: UnitPoint(x: 0.16, y: 0.12),
                startRadius: 12,
                endRadius: maxDimension * 0.56
            )

            RadialGradient(
                colors: [
                    Color(red: 0.36, green: 0.42, blue: 0.98).opacity(0.24),
                    Color(red: 0.28, green: 0.32, blue: 0.78).opacity(0.07),
                    .clear
                ],
                center: UnitPoint(x: 0.86, y: 0.18),
                startRadius: 18,
                endRadius: maxDimension * 0.54
            )

            RadialGradient(
                colors: [
                    Color(red: 0.16, green: 0.62, blue: 0.78).opacity(0.16),
                    .clear
                ],
                center: UnitPoint(x: 0.22, y: 0.88),
                startRadius: 16,
                endRadius: maxDimension * 0.52
            )

            RadialGradient(
                colors: [
                    Color(red: 0.32, green: 0.46, blue: 0.86).opacity(0.18),
                    .clear
                ],
                center: UnitPoint(x: 0.82, y: 0.84),
                startRadius: 16,
                endRadius: maxDimension * 0.48
            )

            RadialGradient(
                colors: [
                    Color.white.opacity(0.055),
                    .clear
                ],
                center: UnitPoint(x: 0.50, y: 0.44),
                startRadius: 0,
                endRadius: max(size.width * 0.62, 180)
            )
        } else {
            RadialGradient(
                colors: [
                    Color(red: 0.47, green: 0.73, blue: 0.98).opacity(0.28),
                    Color(red: 0.68, green: 0.83, blue: 0.98).opacity(0.10),
                    .clear
                ],
                center: UnitPoint(x: 0.14, y: 0.10),
                startRadius: 12,
                endRadius: maxDimension * 0.58
            )

            RadialGradient(
                colors: [
                    Color(red: 0.72, green: 0.78, blue: 0.93).opacity(0.36),
                    Color(red: 0.80, green: 0.84, blue: 0.95).opacity(0.12),
                    .clear
                ],
                center: UnitPoint(x: 0.88, y: 0.16),
                startRadius: 16,
                endRadius: maxDimension * 0.54
            )

            RadialGradient(
                colors: [
                    Color(red: 0.58, green: 0.79, blue: 0.96).opacity(0.22),
                    .clear
                ],
                center: UnitPoint(x: 0.18, y: 0.86),
                startRadius: 14,
                endRadius: maxDimension * 0.50
            )

            RadialGradient(
                colors: [
                    Color(red: 0.78, green: 0.83, blue: 0.91).opacity(0.34),
                    .clear
                ],
                center: UnitPoint(x: 0.86, y: 0.82),
                startRadius: 18,
                endRadius: maxDimension * 0.48
            )

            RadialGradient(
                colors: [
                    Color.white.opacity(0.65),
                    .clear
                ],
                center: UnitPoint(x: 0.50, y: 0.42),
                startRadius: 0,
                endRadius: max(size.width * 0.58, 180)
            )
        }
    }

    private func vignetteOverlay(maxDimension: CGFloat) -> some View {
        RadialGradient(
            colors: [
                .clear,
                colorScheme == .dark
                    ? Color.black.opacity(0.24)
                    : Color(red: 0.52, green: 0.60, blue: 0.72).opacity(0.10)
            ],
            center: .center,
            startRadius: maxDimension * 0.24,
            endRadius: maxDimension * 0.78
        )
    }
}
