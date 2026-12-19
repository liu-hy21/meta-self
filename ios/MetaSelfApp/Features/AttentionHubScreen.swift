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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let scope: String

    private var visibleCards: [PrivacyCard] {
        session.orderedHighFrequencyCards.filter { session.isCardVisible($0) }
    }

    var body: some View {
        let cards = visibleCards

        return GeometryReader { geometry in
            let gap = HomeStyle.gap
            let topPadding: CGFloat = 8
            let bottomPadding: CGFloat = 16
            let headerReserve: CGFloat = session.isPresentationMode ? (48 + gap) : 0
            let totalGap = gap * CGFloat(max(cards.count - 1, 0))
            let usableHeight = geometry.size.height - topPadding - bottomPadding - headerReserve - totalGap
            let fittedHeight = cards.isEmpty ? 0 : usableHeight / CGFloat(cards.count)
            let needsScroll = dynamicTypeSize.isAccessibilitySize || fittedHeight < 72
            let cardHeight = needsScroll ? 88 : fittedHeight

            Group {
                if cards.isEmpty {
                    VStack(spacing: 12) {
                        ContentUnavailableView("暂未选择高频模块", systemImage: "bolt")
                        NavigationLink("前往设置") {
                            AttentionHighFrequencySettingsScreen()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, HomeStyle.gutter)
                } else if needsScroll {
                    ScrollView {
                        cardStack(cards: cards, cardHeight: cardHeight, gap: gap)
                            .padding(.horizontal, HomeStyle.gutter)
                            .padding(.top, topPadding)
                            .padding(.bottom, 32)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    cardStack(cards: cards, cardHeight: cardHeight, gap: gap)
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, topPadding)
                        .padding(.bottom, bottomPadding)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                }
            }
        }
        .background(MetaSelfStyle.background)
        .foregroundStyle(MetaSelfStyle.ink)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    MetaSelfHaptics.lightImpact()
                    withAnimation(MetaSelfMotion.standard) {
                        session.toggleNavigationMode()
                    }
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .foregroundStyle(MetaSelfStyle.ink)
                }
                .accessibilityLabel("切换回领域分类模式")
                .accessibilityIdentifier("home-attention-mode-toggle")
            }
            if !session.isPresentationMode {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(MetaSelfMotion.standard) {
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

    private func cardStack(cards: [PrivacyCard], cardHeight: CGFloat, gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            if session.isPresentationMode {
                HStack {
                    Text("高频")
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .contentShape(Rectangle())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("home-title-高频")
                        .onLongPressGesture(minimumDuration: 2.0) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task { await session.authenticateAndExitPresentationMode() }
                        }
                    Spacer()
                }
                .padding(.top, 2)
                .padding(.bottom, 4)
                .transition(.opacity)
            }

            ForEach(cards) { card in
                cardEntry(card, height: cardHeight)
                    .transition(.opacity)
            }
        }
        .metaselfAnimation(value: cards.map(\.id))
        .metaselfAnimation(value: session.isPresentationMode)
    }

    private func cardEntry(_ card: PrivacyCard, height: CGFloat) -> some View {
        HomePortalLink(title: card.title, hint: card.title) {
            card.destinationView(scope: scope)
        } label: {
            HStack(spacing: 16) {
                HomeGlowIcon(symbol: card.symbol, tint: card.accentColor, size: 28)
                Text(card.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                TactileChevronBadge()
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .tactileSurface(
                MetaSelfStyle.surface,
                radius: HomeStyle.canvasRadius,
                ambientGlow: card.accentColor,
                isElevated: false
            )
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
                        let order = session.highFrequencyOrder(of: card)
                        let selected = order != nil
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
                                if let order {
                                    Text("\(order)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.white)
                                        .frame(width: 24, height: 24)
                                        .background(MetaSelfStyle.mint, in: Circle())
                                } else {
                                    Image(systemName: "circle")
                                        .font(.title3)
                                        .foregroundStyle(blocked ? MetaSelfStyle.muted : MetaSelfStyle.secondary)
                                }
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
