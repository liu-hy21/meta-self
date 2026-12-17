import SwiftUI

enum HomeEntryRole {
    case feature, tile, row
}

extension View {
    @ViewBuilder
    func metaselfZoomDestination(id: some Hashable, namespace: Namespace.ID, enabled: Bool) -> some View {
        if #available(iOS 18.0, *), enabled { navigationTransition(.zoom(sourceID: id, in: namespace)) }
        else { self }
    }

    @ViewBuilder
    func metaselfZoomSource(id: some Hashable, namespace: Namespace.ID, enabled: Bool) -> some View {
        if #available(iOS 18.0, *), enabled { matchedTransitionSource(id: id, in: namespace) }
        else { self }
    }
}

private struct HomeEntryRoleKey: EnvironmentKey {
    static let defaultValue = HomeEntryRole.row
}

extension EnvironmentValues {
    var homeEntryRole: HomeEntryRole {
        get { self[HomeEntryRoleKey.self] }
        set { self[HomeEntryRoleKey.self] = newValue }
    }
}

// Shared TactileGlass geometry for home and detail card surfaces.
enum HomeStyle {
    static let gutter: CGFloat = 16
    static let gap: CGFloat = 12
    static let radius: CGFloat = 22
    static let canvasRadius: CGFloat = 24
    static let rowRadius: CGFloat = 18
    static let featureHeight: CGFloat = 152
    static let tileHeight: CGFloat = 120
    static let rowHeight: CGFloat = 68
    static let iconSize: CGFloat = 36
    static let inset: CGFloat = 16

    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
    static var canvas: RoundedRectangle { RoundedRectangle(cornerRadius: canvasRadius, style: .continuous) }
    static var row: RoundedRectangle { RoundedRectangle(cornerRadius: rowRadius, style: .continuous) }
}

/// Unified OLED Tactile Glass (dark) & Alabaster Hardware (light) home canvas
/// shared by Family, Play, and Personal home tabs.
struct MetaSelfHomeCanvas<Content: View>: View {
    @Environment(AppSession.self) private var session
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: HomeStyle.gap) {
                if session.isPresentationMode {
                    HStack {
                        Text(title)
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .contentShape(Rectangle())
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("home-title-" + title)
                            .onLongPressGesture(minimumDuration: 2.0) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { await session.authenticateAndExitPresentationMode() }
                            }
                        Spacer()
                    }
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                }

                content()
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 4)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(MetaSelfStyle.background)
        .foregroundStyle(MetaSelfStyle.ink)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
        .toolbar {
            if !session.isPresentationMode {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            session.enterPresentationMode()
                        }
                    } label: {
                        Image(systemName: "eye.slash")
                            .foregroundStyle(MetaSelfStyle.ink)
                    }
                    .accessibilityLabel("进入展示模式")
                    .accessibilityIdentifier("home-privacy-enter")
                }
            }
        }
    }
}

/// Tactile navigation link wrapper preserving accessibility labels, hints, and identifiers.
struct HomePortalLink<Label: View, Destination: View>: View {
    let title: String
    let hint: String
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Label

    var body: some View {
        NavigationLink {
            destination()
                .onAppear {
                    TelemetryStore.active?.track(category: "navigation", name: "card.open", module: title)
                }
        } label: {
            label()
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityIdentifier("home-entry-" + title)
    }
}

/// Standardized TactileGlass surface:
/// - Dark mode: OLED graphite fill + optional top-left localized radial glow + directional top-light specular rim (no drop shadows).
/// - Light mode: Crisp white alabaster fill + subtle tint + hairline bevel + whisper-soft elevation shadow.
struct TactileSurfaceModifier<Fill: ShapeStyle>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale

    let fill: Fill
    let radius: CGFloat
    let ambientGlow: Color?
    let glowCenter: UnitPoint
    let glowRadius: CGFloat
    let isElevated: Bool

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(fill)

                    if let ambientGlow {
                        RadialGradient(
                            colors: [
                                ambientGlow.opacity(colorScheme == .dark ? 0.24 : 0.11),
                                ambientGlow.opacity(colorScheme == .dark ? 0.06 : 0.02),
                                .clear
                            ],
                            center: glowCenter,
                            startRadius: 2,
                            endRadius: glowRadius
                        )
                    }
                }
                .clipShape(shape)
            }
            .clipShape(shape)
            .overlay {
                rimStroke
                    .allowsHitTesting(false)
            }
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(isElevated ? 0.065 : 0.032),
                radius: isElevated ? 12 : 6,
                x: 0,
                y: isElevated ? 4 : 2
            )
            .contentShape(shape)
    }

    @ViewBuilder
    private var rimStroke: some View {
        if contrast == .increased {
            shape.strokeBorder(
                MetaSelfStyle.ink.opacity(0.62),
                lineWidth: 1.5
            )
        } else {
            shape.strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.white.opacity(isElevated ? 0.22 : 0.15), Color.white.opacity(0.04)]
                        : [Color.white.opacity(0.95), Color.black.opacity(0.075)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: colorScheme == .dark ? 0.75 : max(0.67, 1 / displayScale)
            )
        }
    }
}

/// Backward-compatible wrapper preserving existing `.homeSurface(...)` call sites across the app.
struct HomeSurfaceModifier<Fill: ShapeStyle>: ViewModifier {
    let fill: Fill
    let strokeColor: Color
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.modifier(
            TactileSurfaceModifier(
                fill: fill,
                radius: radius,
                ambientGlow: nil,
                glowCenter: .topLeading,
                glowRadius: 110,
                isElevated: false
            )
        )
    }
}

extension View {
    func homeSurface<Fill: ShapeStyle>(
        _ fill: Fill,
        stroke: Color = MetaSelfStyle.ink,
        radius: CGFloat = HomeStyle.canvasRadius
    ) -> some View {
        modifier(HomeSurfaceModifier(fill: fill, strokeColor: stroke, radius: radius))
    }

    func tactileSurface<Fill: ShapeStyle>(
        _ fill: Fill = MetaSelfStyle.surface,
        radius: CGFloat = HomeStyle.radius,
        ambientGlow: Color? = nil,
        glowCenter: UnitPoint = .topLeading,
        glowRadius: CGFloat = 115,
        isElevated: Bool = false
    ) -> some View {
        modifier(
            TactileSurfaceModifier(
                fill: fill,
                radius: radius,
                ambientGlow: ambientGlow,
                glowCenter: glowCenter,
                glowRadius: glowRadius,
                isElevated: isElevated
            )
        )
    }

    /// Native iOS 26 Liquid Glass capsule/circle helper with clean fallback on earlier OS versions.
    @ViewBuilder
    func tactileGlassChrome<S: InsettableShape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.18), Color.white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                }
        }
    }
}

/// Subtle hardware dot-matrix grid backdrop used inside hero cards.
struct HomeDotGridBackdrop: View {
    var spacing: CGFloat = 7
    var dotSize: CGFloat = 1.4
    var color: Color = MetaSelfStyle.dotMatrixOff

    var body: some View {
        Canvas { context, size in
            guard spacing > 0 else { return }
            let cols = Int(size.width / spacing)
            let rows = Int(size.height / spacing)
            let offsetX = (size.width - CGFloat(cols) * spacing) / 2
            let offsetY = (size.height - CGFloat(rows) * spacing) / 2
            for row in 0...rows {
                for col in 0...cols {
                    let rect = CGRect(
                        x: offsetX + CGFloat(col) * spacing - dotSize / 2,
                        y: offsetY + CGFloat(row) * spacing - dotSize / 2,
                        width: dotSize,
                        height: dotSize
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Adaptive two-column grid that collapses into a clean vertical stack at large text sizes.
struct HomeAdaptiveColumns<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing: CGFloat = HomeStyle.gap
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        let layout = typeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        layout {
            leading()
            trailing()
        }
    }
}

// MARK: - Shared Inner-Page TactileGlass Primitives

/// Standardized inner-page TactileGlass container replacing ad-hoc rounded rectangles.
struct TactileCard<Content: View>: View {
    var radius: CGFloat = 24
    var padding: CGFloat = 18
    var spacing: CGFloat = 14
    var ambientGlow: Color? = nil
    var glowCenter: UnitPoint = .topLeading
    var glowRadius: CGFloat = 140
    var isElevated: Bool = false
    var showDotGrid: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            if showDotGrid {
                HomeDotGridBackdrop(spacing: 8, dotSize: 1.3)
                    .mask {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.45), .black],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
            }

            VStack(alignment: .leading, spacing: spacing, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(padding)
        }
        .tactileSurface(
            isElevated ? MetaSelfStyle.featuredSurface : MetaSelfStyle.surface,
            radius: radius,
            ambientGlow: ambientGlow,
            glowCenter: glowCenter,
            glowRadius: glowRadius,
            isElevated: isElevated
        )
    }
}

/// Recessed hardware surface modifier for nested tiles, search fields, and code/ingredient wells.
struct TactileRecessedModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let radius: CGFloat

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background(MetaSelfStyle.surfaceRecessed, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.black.opacity(0.45), Color.white.opacity(0.08)]
                            : [Color.black.opacity(0.08), Color.white.opacity(0.85)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
            }
            .contentShape(shape)
    }
}

extension View {
    func tactileRecessed(radius: CGFloat = 14) -> some View {
        modifier(TactileRecessedModifier(radius: radius))
    }
}

/// Hairline dashed separator matching the TactileGlass hardware aesthetic.
struct TactileDashedDivider: View {
    var color: Color = MetaSelfStyle.border
    var dash: [CGFloat] = [2, 4]

    var body: some View {
        GeometryReader { geo in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: dash))
        }
        .frame(height: 1)
    }
}

/// Unified inner-page section header with glowing icon and optional trailing link/button.
struct TactileSectionHeader<Action: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let symbol: String
    var tint: Color = MetaSelfStyle.accent
    @ViewBuilder let action: () -> Action

    var body: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 10) {
                HomeGlowIcon(symbol: symbol, tint: tint, size: 17)
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action()
        }
    }
}

/// Sleek recessed progress track with luminous fill bar.
struct TactileProgressTrack: View {
    @Environment(\.colorScheme) private var colorScheme
    let fraction: Double
    var tint: Color = MetaSelfStyle.accent
    var height: CGFloat = 6

    var body: some View {
        let clamped = min(1, max(0, fraction))
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                if clamped > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(height, CGFloat(clamped) * proxy.size.width))
                        .shadow(color: colorScheme == .dark ? tint.opacity(0.55) : .clear, radius: 4)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Subtle circular trailing chevron matching home cards.
struct TactileChevronBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    var symbol: String = "chevron.right"

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(MetaSelfStyle.secondary)
            .frame(width: 26, height: 26)
            .background(
                colorScheme == .dark ? Color.white.opacity(0.05) : MetaSelfStyle.surfaceRecessed.opacity(0.75),
                in: Circle()
            )
            .accessibilityHidden(true)
    }
}

/// Compact recessed status banner for offline/error states.
struct TactileStatusBanner: View {
    var offlineText: String? = nil
    var errorText: String? = nil
    var canRetry: Bool = false
    var busy: Bool = false
    var onRetry: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let offlineText {
                Label(offlineText, systemImage: "wifi.slash")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.amber)
            }
            if let errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
                if canRetry, let onRetry {
                    Button("重试", action: onRetry)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.accent)
                        .disabled(busy)
                        .frame(minHeight: 36)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .tactileRecessed(radius: 14)
    }
}

/// Recessed hardware sliding pill tab switcher — single unified tab bar component across MetaSelf.
struct TactileSlidingTabs<Option: Hashable>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var thumbNamespace

    let options: [Option]
    let selection: Option
    let title: (Option) -> String
    var symbol: ((Option) -> String)? = nil
    var dotColor: ((Option) -> Color)? = nil
    var accessibilityLabel: ((Option) -> String)? = nil
    var identifier: ((Option) -> String)? = nil
    var containerIdentifier: String? = nil
    var compact: Bool = false
    var scrollable: Bool = false
    let onSelect: (Option) -> Void

    private var rowHeight: CGFloat { compact ? 36 : 42 }
    private var trackRadius: CGFloat { compact ? 22 : 25 }

    var body: some View {
        Group {
            if scrollable {
                ScrollView(.horizontal) {
                    tabRow(equalWidth: false)
                        .padding(4)
                        .tactileRecessed(radius: trackRadius)
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
            } else {
                tabRow(equalWidth: true)
                    .padding(4)
                    .tactileRecessed(radius: trackRadius)
            }
        }
        .accessibilityElement(children: .contain)
        .modifier(OptionalContainerIdentifierModifier(identifier: containerIdentifier))
    }

    private func tabRow(equalWidth: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                let indicator = dotColor?(option) ?? MetaSelfStyle.accent
                let labelText = title(option)
                Button {
                    guard !isSelected else { return }
                    onSelect(option)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    HStack(spacing: 5) {
                        if isSelected {
                            Circle()
                                .fill(indicator)
                                .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
                                .shadow(color: colorScheme == .dark ? indicator.opacity(0.8) : .clear, radius: 4)
                                .accessibilityHidden(true)
                        } else if let symbolName = symbol?(option) {
                            Image(systemName: symbolName)
                                .font(.system(size: compact ? 12 : 13, weight: .medium))
                                .accessibilityHidden(true)
                        }
                        Text(labelText)
                            .font((compact ? Font.caption : Font.subheadline).weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .foregroundStyle(isSelected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                    .padding(.horizontal, equalWidth ? 6 : 14)
                    .frame(maxWidth: equalWidth ? .infinity : nil)
                    .frame(minHeight: rowHeight)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(MetaSelfStyle.surfaceElevated)
                                .overlay {
                                    Capsule()
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: colorScheme == .dark
                                                    ? [Color.white.opacity(0.22), Color.white.opacity(0.05)]
                                                    : [Color.white.opacity(0.95), Color.black.opacity(0.08)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 0.75
                                        )
                                }
                                .shadow(
                                    color: colorScheme == .dark ? .clear : Color.black.opacity(0.07),
                                    radius: 6,
                                    y: 2
                                )
                                .matchedGeometryEffect(id: "tactile-sliding-tab-thumb", in: thumbNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabel?(option) ?? labelText)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .modifier(OptionalContainerIdentifierModifier(identifier: identifier?(option)))
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.84), value: selection)
    }
}

private struct OptionalContainerIdentifierModifier: ViewModifier {
    let identifier: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let identifier, !identifier.isEmpty {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}
