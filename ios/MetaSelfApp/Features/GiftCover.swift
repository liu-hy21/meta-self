import SwiftUI

struct GiftPalette {
    let artwork: String
    let cabinet: Color
    let foil: Color
    let paper: Color
    let ink: Color

    private init(artwork: String, cabinet: UInt32, foil: UInt32, paper: UInt32, darkPaper: UInt32, ink: UInt32) {
        self.artwork = artwork
        self.cabinet = MetaSelfStyle.adaptive(cabinet, cabinet)
        self.foil = MetaSelfStyle.adaptive(foil, foil)
        self.paper = MetaSelfStyle.adaptive(paper, darkPaper)
        self.ink = MetaSelfStyle.adaptive(ink, foil)
    }

    static let evergreen = Self(artwork: "GiftEldersCover", cabinet: 0x24291D, foil: 0xEBCFA1,
                                paper: 0xF8F4E8, darkPaper: 0x292E25, ink: 0x41513A)
    static let berry = Self(artwork: "GiftPartnerCover", cabinet: 0x3D1821, foil: 0xF5CBC7,
                            paper: 0xFBF0EF, darkPaper: 0x36262D, ink: 0x7A384E)
}

enum GiftStyle {
    static let radius: CGFloat = 24
    static let gap: CGFloat = 16
    static let paperInset: CGFloat = 16
    static let photoHeight: CGFloat = 158
    static let revealDuration: Double = 0.32

    static let coverInk = Color(red: 1, green: 0.96, blue: 0.90)
    static var cover: RoundedRectangle { .rect(cornerRadius: radius) }
}

struct GiftHomeCover: View {
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text("礼物").font(.title2.weight(.semibold))
                Text("送长辈 · 送恋人")
                    .font(.subheadline)
                    .foregroundStyle(GiftPalette.berry.foil)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            GiftGlassArrow()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(minHeight: 92)
        .foregroundStyle(GiftStyle.coverInk)
        .background {
            GiftArtwork(palette: .berry)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.94), location: 0),
                                           .init(color: .black.opacity(0.76), location: 0.55),
                                           .init(color: .black.opacity(0.20), location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }
        }
        .clipShape(GiftStyle.cover)
        .contentShape(GiftStyle.cover)
    }
}

struct GiftCollectionCover: View {
    let title: String
    let count: Int
    let palette: GiftPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GiftArtwork(palette: palette)
                .frame(height: GiftStyle.photoHeight)
                .overlay(alignment: .bottomTrailing) {
                    GiftGlassArrow().padding(12)
                }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title).font(.title2.weight(.semibold))
                Spacer(minLength: 0)
                if count > 0 {
                    Text("\(count) 份灵感")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(GiftStyle.paperInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.paper)
        }
        .foregroundStyle(MetaSelfStyle.ink)
        .clipShape(GiftStyle.cover)
        .overlay { GiftStyle.cover.strokeBorder(palette.ink.opacity(0.17)).allowsHitTesting(false) }
        .contentShape(GiftStyle.cover)
        .accessibilityElement(children: .combine)
    }
}

struct GiftUnwrappedHeader: View {
    let palette: GiftPalette
    let opened: Bool
    let count: Int
    let add: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GiftArtwork(palette: palette)
                .frame(height: 142)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    tally
                    Spacer(minLength: 0)
                    addButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    tally
                    addButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(GiftStyle.paperInset)
            .background(palette.paper, in: GiftStyle.cover)
            .overlay { GiftStyle.cover.strokeBorder(palette.ink.opacity(0.16)).allowsHitTesting(false) }
            .offset(y: opened ? 0 : 20)
            .opacity(opened ? 1 : 0.82)
            .padding(.horizontal, 10)
            .padding(.top, -20)
        }
        .padding(.bottom, 10)
        .background(palette.cabinet, in: GiftStyle.cover)
        .clipShape(GiftStyle.cover)
    }

    private var tally: some View {
        Text(count == 0 ? "还没有礼物灵感" : "\(count) 份灵感")
            .font(.headline)
            .foregroundStyle(MetaSelfStyle.ink)
            .monospacedDigit()
    }

    private var addButton: some View {
        Button(action: add) {
            Label("记一份礼物", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GiftStyle.coverInk)
                .padding(.horizontal, 15)
                .frame(minHeight: 44)
                .background(palette.cabinet, in: .capsule)
                .overlay { Capsule().strokeBorder(palette.foil.opacity(0.48)).allowsHitTesting(false) }
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("gift-add")
    }
}

private struct GiftArtwork: View {
    let palette: GiftPalette

    var body: some View {
        GeometryReader { geometry in
            Image(palette.artwork)
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .background(palette.cabinet)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct GiftGlassArrow: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Image(systemName: "arrow.up.right")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(GiftStyle.coverInk)
            .frame(width: 36, height: 36)
            .background {
                if reduceTransparency || contrast == .increased {
                    Circle().fill(.black)
                } else {
                    Circle().fill(.ultraThinMaterial)
                        .overlay { Circle().fill(.black.opacity(0.44)) }
                }
            }
            .overlay { Circle().strokeBorder(.white.opacity(contrast == .increased ? 0.9 : 0.32)) }
            .accessibilityHidden(true)
    }
}

