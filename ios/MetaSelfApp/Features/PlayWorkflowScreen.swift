import SwiftUI

struct PlayWorkflowScreen: View {
    @Environment(AppSession.self) private var session
    @State private var section = Section.aiShowcase
    @State private var showcaseMode = ShowcaseSubMode.management

    private enum Section: String, CaseIterable {
        case aiShowcase, offline, onlineChat

        var title: String {
            switch self {
            case .aiShowcase: "展示面"
            case .offline: "线下"
            case .onlineChat: "线上聊天"
            }
        }
    }

    private var showcaseStore: ShowcaseStore {
        ShowcaseStore.shared(for: session.active?.scope ?? "default")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: HomeStyle.gap) {
                sectionPicker

                switch section {
                case .aiShowcase:
                    showcaseSubModePicker
                    if showcaseMode == .management {
                        ShowcaseManagementView(store: showcaseStore)
                    } else {
                        ShowcaseExperienceView(store: showcaseStore) {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                showcaseMode = .management
                            }
                        }
                    }
                case .offline:
                    offlineEntry
                case .onlineChat:
                    Text("暂无内容")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(maxWidth: .infinity, minHeight: 148)
                        .background(MetaSelfStyle.surface, in: HomeStyle.card)
                        .accessibilityIdentifier("play-workflow-section-" + section.rawValue)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle("全流程")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var showcaseSubModePicker: some View {
        TactileSlidingTabs(
            options: ShowcaseSubMode.allCases,
            selection: showcaseMode,
            title: \.title,
            symbol: \.symbol,
            dotColor: \.accent,
            identifier: { "showcase-submode-\($0.rawValue)" },
            compact: true
        ) { showcaseMode = $0 }
    }

    private var offlineEntry: some View {
        HomePortalLink(title: "搭讪", hint: "查看搭讪板块") {
            ContentUnavailableView("暂无内容", systemImage: "bubble.left.and.bubble.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .metaselfSurface()
                .navigationTitle("搭讪")
                .navigationBarTitleDisplayMode(.inline)
        } label: {
            HomeModuleBar(title: "搭讪", symbol: "bubble.left.and.bubble.right", accent: MetaSelfStyle.info)
        }
    }

    private var sectionPicker: some View {
        TactileSlidingTabs(
            options: Section.allCases,
            selection: section,
            title: { $0.title },
            dotColor: {
                switch $0 {
                case .aiShowcase: MetaSelfStyle.violet
                case .offline: MetaSelfStyle.amber
                case .onlineChat: MetaSelfStyle.info
                }
            },
            identifier: { "play-workflow-tab-" + $0.rawValue }
        ) { section = $0 }
    }
}
