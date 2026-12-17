import MetaSelfCore
import SwiftUI

// MARK: - Shared Card Routing & Visual Accent Registry

extension PrivacyCard {
    var accentColor: Color {
        switch self {
        case .kitchen: MetaSelfStyle.amber
        case .chores: MetaSelfStyle.mint
        case .support: MetaSelfStyle.info
        case .renovation: MetaSelfStyle.coral
        case .gifts: MetaSelfStyle.dataPink
        case .householdAssets: MetaSelfStyle.violet
        case .finance: MetaSelfStyle.dataPink
        case .workflow: MetaSelfStyle.info
        case .english: MetaSelfStyle.violet
        case .places: MetaSelfStyle.amber
        case .quotes: MetaSelfStyle.mint
        case .wardrobe: MetaSelfStyle.coral
        case .body: MetaSelfStyle.mint
        case .mind: MetaSelfStyle.amber
        case .work: MetaSelfStyle.info
        case .ideas: MetaSelfStyle.violet
        case .digitalAssets: MetaSelfStyle.mint
        case .relation: MetaSelfStyle.hardwareRed
        }
    }

    @MainActor
    @ViewBuilder
    func destinationView(scope: String) -> some View {
        switch self {
        case .kitchen: KitchenWorkspaceScreen()
        case .chores: ChoresWorkspaceScreen()
        case .support: SupportWorkspaceScreen()
        case .renovation: MyHomeScreen(scope: scope)
        case .gifts: FamilyGiftsScreen()
        case .householdAssets: HouseholdAssetsScreen()
        case .finance: FinanceScreen()
        case .workflow: PlayWorkflowScreen()
        case .english: EnglishTravelScreen()
        case .places: PlaySavedPlacesScreen()
        case .quotes: PlayQuotesScreen()
        case .wardrobe: WardrobeScreen()
        case .body: BodyWorkspaceScreen()
        case .mind: MindWorkspaceScreen()
        case .work: WorkWorkspaceScreen()
        case .ideas: IdeaAssetsScreen()
        case .digitalAssets: DigitalAssetsScreen()
        case .relation: RelationWorkspaceScreen()
        }
    }
}

// MARK: - Attention Tier Hub Screen (高频 / 低频)

@MainActor
struct AttentionHubScreen: View {
    @Environment(AppSession.self) private var session
    let tier: AttentionTier
    let scope: String
    let music: MusicPlayer

    @State private var showingTierSettings = false

    private var visibleCards: [PrivacyCard] {
        session.cards(in: tier).filter { session.isCardVisible($0) }
    }

    var body: some View {
        let cards = visibleCards
        let pairCount = cards.count / 2

        return MetaSelfHomeCanvas(title: tier.title) {
            if cards.isEmpty {
                ContentUnavailableView("暂无模块", systemImage: tier.symbol)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                ForEach(0..<pairCount, id: \.self) { row in
                    HomeAdaptiveColumns {
                        cardEntry(cards[row * 2], asRow: false)
                    } trailing: {
                        cardEntry(cards[row * 2 + 1], asRow: false)
                    }
                }
                if !cards.count.isMultiple(of: 2), let last = cards.last {
                    cardEntry(last, asRow: true)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink { MusicScreen(player: music) } label: {
                    Label("音乐", systemImage: "music.note")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-music")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        session.toggleNavigationMode()
                    }
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .foregroundStyle(MetaSelfStyle.ink)
                }
                .accessibilityLabel("切换回领域分类模式")
                .accessibilityIdentifier("home-attention-mode-toggle")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingTierSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(MetaSelfStyle.ink)
                }
                .accessibilityLabel("调整高频与低频模块")
                .accessibilityIdentifier("attention-tier-customize")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { AccountSettingsScreen() } label: {
                    Label("设置", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-settings")
            }
        }
        .sheet(isPresented: $showingTierSettings) {
            AttentionTierSettingsSheet()
        }
    }

    private func cardEntry(_ card: PrivacyCard, asRow: Bool) -> some View {
        HomePortalLink(title: card.title, hint: card.title) {
            card.destinationView(scope: scope)
        } label: {
            if asRow {
                HomeModuleBar(title: card.title, symbol: card.symbol, accent: card.accentColor)
            } else {
                HomeModuleCard(
                    title: card.title,
                    symbol: card.symbol,
                    accent: card.accentColor,
                    height: HomeStyle.tileHeight
                )
            }
        }
    }
}

// MARK: - Attention Tier Customizer Sheet

struct AttentionTierSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session

    var body: some View {
        NavigationStack {
            List {
                ForEach(PrivacyCard.Section.allCases) { section in
                    Section(section.title) {
                        ForEach(PrivacyCard.cards(in: section)) { card in
                            let current = session.attentionTier(for: card)
                            HStack(spacing: 12) {
                                Image(systemName: card.symbol)
                                    .foregroundStyle(card.accentColor)
                                    .frame(width: 22)
                                Text(card.title)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Picker("", selection: Binding(
                                    get: { current },
                                    set: { next in session.setAttentionTier(next, for: card) }
                                )) {
                                    Text("高频").tag(AttentionTier.high)
                                    Text("低频").tag(AttentionTier.low)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 112)
                            }
                        }
                    }
                    .metaselfRowSurface()
                }
            }
            .metaselfSurface()
            .navigationTitle("注意力分级")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
