import SwiftUI

struct MetaSelfHomeEntry<Destination: View>: View {
    enum Prominence { case featured, standard, compact }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String
    let symbol: String
    let hint: String
    var prominence: Prominence = .standard
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            Group {
                if dynamicTypeSize.isAccessibilitySize || prominence == .compact {
                    compactLabel
                } else if prominence == .featured {
                    featuredLabel
                } else {
                    standardLabel
                }
            }
            .foregroundStyle(MetaSelfStyle.ink)
            .padding(prominence == .featured ? 28 : 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(border, lineWidth: contrast == .increased ? 1.5 : 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityIdentifier("home-entry-" + title)
    }

    private var featuredLabel: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 28) {
                Text(title)
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "arrow.right")
                    .font(.body.weight(.medium))
                    .frame(width: 40, height: 40)
                    .foregroundStyle(MetaSelfStyle.accent)
                    .background(MetaSelfStyle.highlight, in: Circle())
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Image(systemName: symbol)
                .font(.system(size: 60, weight: .ultraLight))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(width: 128, height: 128)
                .background(MetaSelfStyle.selection, in: Circle())
                .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 0.75) }
                .accessibilityHidden(true)
        }
        .frame(minHeight: 156, alignment: .leading)
    }

    private var standardLabel: some View {
        VStack(alignment: .leading, spacing: 28) {
            Image(systemName: symbol)
                .font(.title.weight(.regular))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(height: 36, alignment: .leading)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.accent.opacity(0.7))
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 112, alignment: .leading)
    }

    private var compactLabel: some View {
        HStack(spacing: 20) {
            Image(systemName: symbol)
                .font(.title2.weight(.regular))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(minWidth: 32)
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right")
                .font(.body.weight(.medium))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 32)
    }

    private var background: Color {
        switch prominence {
        case .featured: MetaSelfStyle.featuredSurface
        case .standard: MetaSelfStyle.surface
        case .compact: MetaSelfStyle.accent.opacity(colorScheme == .dark ? 0.12 : 0.065)
        }
    }

    private var border: Color {
        contrast == .increased ? MetaSelfStyle.accent.opacity(0.55) : MetaSelfStyle.border
    }
}
