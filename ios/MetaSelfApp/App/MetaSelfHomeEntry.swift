import SwiftUI

/// Restrained glowing icon badge matching the TactileGlass OLED Bento aesthetic.
struct HomeGlowIcon: View {
    @Environment(\.colorScheme) private var colorScheme

    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(colorScheme == .dark ? 0.28 : 0.14))
                .frame(width: size * 1.55, height: size * 1.55)
                .blur(radius: colorScheme == .dark ? 8 : 5)

            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(tint)
        }
        .frame(width: size * 1.5, height: size * 1.5)
        .accessibilityHidden(true)
    }
}

/// Flagship TactileGlass Hero Card shared across Family (厨房), Play (财商), and Personal (身体).
/// Combines a dark graphite OLED glass surface (or crisp alabaster hardware card in light mode),
/// directional top-light specular rim, localized semantic glow, and right-side dot-matrix/pixel motif.
struct HomeHeroCard<Motif: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let symbol: String
    var accent: Color = MetaSelfStyle.accent
    var height: CGFloat = HomeStyle.featureHeight
    @ViewBuilder let motif: () -> Motif

    private var heroFill: LinearGradient {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(red: 0.095, green: 0.098, blue: 0.115), Color(red: 0.062, green: 0.064, blue: 0.075)]
                : [Color.white, Color(red: 0.985, green: 0.986, blue: 0.992)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if !typeSize.isAccessibilitySize {
                HomeDotGridBackdrop(
                    spacing: 8,
                    dotSize: 1.3,
                    color: MetaSelfStyle.dotMatrixOff.opacity(colorScheme == .dark ? 0.85 : 0.70)
                )
                .mask {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.45), .black],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }

                motif()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    HomeGlowIcon(symbol: symbol, tint: accent, size: 22)

                    Spacer(minLength: 0)

                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 28, height: 28)
                        .background(
                            colorScheme == .dark ? Color.white.opacity(0.06) : MetaSelfStyle.surfaceRecessed.opacity(0.75),
                            in: Circle()
                        )
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.05),
                                    lineWidth: 0.67
                                )
                        }
                        .accessibilityHidden(true)
                }

                Spacer(minLength: 0)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                        .shadow(color: accent.opacity(colorScheme == .dark ? 0.8 : 0.3), radius: 4)
                        .accessibilityHidden(true)
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(
            minHeight: typeSize.isAccessibilitySize ? 104 : height,
            maxHeight: typeSize.isAccessibilitySize ? nil : height
        )
        .tactileSurface(
            heroFill,
            radius: HomeStyle.canvasRadius,
            ambientGlow: accent,
            glowCenter: .topLeading,
            glowRadius: 150,
            isElevated: true
        )
    }
}

/// TactileGlass 2x2 Bento module tile with top-left localized semantic glow, specular rim, and clean hierarchy.
struct HomeModuleCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let title: String
    let symbol: String
    var accent: Color = MetaSelfStyle.accent
    var height: CGFloat = HomeStyle.tileHeight

    var body: some View {
        Group {
            if typeSize >= .xxxLarge {
                HStack(spacing: 14) {
                    HomeGlowIcon(symbol: symbol, tint: accent, size: 20)
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        HomeGlowIcon(symbol: symbol, tint: accent, size: 20)
                        Spacer(minLength: 0)
                        Circle()
                            .fill(MetaSelfStyle.muted.opacity(0.45))
                            .frame(width: 4, height: 4)
                            .padding(.top, 4)
                            .accessibilityHidden(true)
                    }

                    Spacer(minLength: 0)

                    Text(title)
                        .font(.headline.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
            }
        }
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.radius,
            ambientGlow: accent,
            glowCenter: .topLeading,
            glowRadius: 108,
            isElevated: false
        )
    }
}

/// Sleek full-width TactileGlass row card (matching the session capsule rows in TactileGlassUI).
struct HomeModuleBar: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let symbol: String
    var accent: Color = MetaSelfStyle.accent
    var height: CGFloat = HomeStyle.rowHeight

    var body: some View {
        HStack(spacing: 14) {
            HomeGlowIcon(symbol: symbol, tint: accent, size: 19)

            Text(title)
                .font(.headline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
                .frame(width: 26, height: 26)
                .background(
                    colorScheme == .dark ? Color.white.opacity(0.05) : MetaSelfStyle.surfaceRecessed.opacity(0.75),
                    in: Circle()
                )
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.rowRadius,
            ambientGlow: accent,
            glowCenter: .leading,
            glowRadius: 110,
            isElevated: false
        )
    }
}

/// Quiet vessel preserved for any secondary/legacy call sites.
struct HomeIconVessel: View {
    let symbol: String
    var accent: Color = MetaSelfStyle.accent

    var body: some View {
        HomeGlowIcon(symbol: symbol, tint: accent, size: 19)
    }
}

/// Dual photographic jewel banner reserved exclusively for the Gift module,
/// upgraded with TactileGlass specular rim and subtle frosted indicator.
struct HomeGiftBanner: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let title: String
    let leadingImage: String
    let trailingImage: String
    var height: CGFloat = 114
    var titleColor: Color = GiftStyle.coverInk

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            HStack(spacing: 2) {
                photoSlice(leadingImage)
                photoSlice(trailingImage)
            }
            .background(Color.black.opacity(0.18))
            .accessibilityHidden(true)

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.06), location: 0.0),
                    .init(color: .black.opacity(0.28), location: 0.48),
                    .init(color: .black.opacity(0.82), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .accessibilityHidden(true)

            HStack(alignment: .bottom) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(titleColor)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(titleColor.opacity(0.92))
                    .frame(width: 28, height: 28)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    }
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
        }
        .frame(maxWidth: .infinity)
        .frame(
            minHeight: typeSize >= .xxxLarge ? 112 : height,
            maxHeight: typeSize >= .xxxLarge ? nil : height
        )
        .clipShape(HomeStyle.canvas)
        .overlay {
            HomeStyle.canvas.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(contrast == .increased ? 0.65 : 0.24),
                        Color.white.opacity(0.06)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: contrast == .increased ? 1.5 : 0.85
            )
            .allowsHitTesting(false)
        }
        .shadow(
            color: colorScheme == .dark ? .clear : Color.black.opacity(0.08),
            radius: 10,
            x: 0,
            y: 4
        )
        .contentShape(HomeStyle.canvas)
    }

    private func photoSlice(_ name: String) -> some View {
        GeometryReader { proxy in
            Image(name)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
    }
}
