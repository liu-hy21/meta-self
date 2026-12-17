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

// MARK: - Attention High-Frequency Hub Screen (精选 ≤ 5)

@MainActor
struct AttentionHubScreen: View {
    @Environment(AppSession.self) private var session
    let scope: String

    private var visibleCards: [PrivacyCard] {
        session.orderedHighFrequencyCards.filter { session.isCardVisible($0) }
    }

    var body: some View {
        let cards = visibleCards
        let pairCount = cards.count / 2

        return MetaSelfHomeCanvas(title: "高频") {
            if cards.isEmpty {
                VStack(spacing: 12) {
                    ContentUnavailableView("暂未选择高频模块", systemImage: "bolt")
                    NavigationLink("前往设置调整注意力分级") {
                        AttentionHighFrequencySettingsScreen()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.accent)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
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
                NavigationLink { AccountSettingsScreen() } label: {
                    Label("设置", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-settings")
            }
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

// MARK: - High-Frequency Settings Screen (Hard Limit: 5, Hosted in Settings)

struct AttentionHighFrequencySettingsScreen: View {
    @Environment(AppSession.self) private var session
    @State private var limitNotice = false

    private var selectedCount: Int { session.highFrequencyCards.count }
    private var reachedLimit: Bool { selectedCount >= PrivacyCard.maxHighFrequencyCount }

    var body: some View {
        List {
            Section {
                HStack {
                    Label("已精挑细选", systemImage: "bolt.fill")
                        .foregroundStyle(MetaSelfStyle.amber)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(selectedCount) / \(PrivacyCard.maxHighFrequencyCount)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(reachedLimit ? MetaSelfStyle.amber : MetaSelfStyle.ink)
                }
                Text(limitNotice
                     ? "最多保留 \(PrivacyCard.maxHighFrequencyCount) 个高频模块，请先取消一项后再替换。"
                     : "注意力模式不展示低频入口，最多精选 \(PrivacyCard.maxHighFrequencyCount) 个常用模块；其余模块可随时切回领域模式访问。")
                    .font(.footnote)
                    .foregroundStyle(limitNotice ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
            }
            .metaselfRowSurface()

            ForEach(PrivacyCard.Section.allCases) { section in
                Section(section.title) {
                    ForEach(PrivacyCard.cards(in: section)) { card in
                        let selected = session.isHighFrequency(card)
                        let blocked = !selected && reachedLimit
                        Button {
                            if selected {
                                limitNotice = false
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                session.setHighFrequency(false, for: card)
                            } else if session.setHighFrequency(true, for: card) {
                                limitNotice = false
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } else {
                                limitNotice = true
                                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: card.symbol)
                                    .foregroundStyle(blocked ? MetaSelfStyle.muted : card.accentColor)
                                    .frame(width: 22)
                                Text(card.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(blocked ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selected ? MetaSelfStyle.mint : (blocked ? MetaSelfStyle.muted : MetaSelfStyle.secondary))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .opacity(blocked ? 0.55 : 1)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .metaselfRowSurface()
            }

            Section {
                Button("恢复推荐 5 项（家务、工作、好吃加好玩、厨房、财商）") {
                    limitNotice = false
                    session.resetHighFrequencyCardsToDefault()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.accent)
            }
            .metaselfRowSurface()
        }
        .metaselfSurface()
        .navigationTitle("注意力分级")
        .navigationBarTitleDisplayMode(.inline)
    }
}
