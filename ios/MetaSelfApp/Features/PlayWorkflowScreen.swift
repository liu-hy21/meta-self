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
        VStack(spacing: 0) {
            sectionPicker
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.top, 10)
                .padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 16) {
                    switch section {
                    case .aiShowcase:
                        showcaseSubModePicker
                        if showcaseMode == .management {
                            ShowcaseManagementView(store: showcaseStore)
                        } else {
                            ShowcaseIssuesView(store: showcaseStore)
                        }
                    case .offline:
                        offlineEntry
                    case .onlineChat:
                        TactileCard(radius: HomeStyle.canvasRadius, padding: 28, spacing: 10) {
                            HomeGlowIcon(symbol: "message", tint: MetaSelfStyle.info, size: 22)
                            Text("暂无内容")
                                .font(.subheadline)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("play-workflow-section-" + section.rawValue)
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            .id(section)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .transaction { $0.animation = nil }
        }
        .metaselfSurface()
        .navigationTitle("全流程")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await LocalDocumentsSync.syncAll(scope: session.active?.scope ?? "default", session: session)
        }
        .refreshable {
            await LocalDocumentsSync.syncAll(scope: session.active?.scope ?? "default", session: session)
        }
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
