import SwiftUI

struct PlayWorkflowScreen: View {
    @State private var section = Section.aiShowcase

    private enum Section: String, CaseIterable {
        case aiShowcase, offline, onlineChat

        var title: String {
            switch self {
            case .aiShowcase: "AI 展示面"
            case .offline: "线下"
            case .onlineChat: "线上聊天"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                sectionPicker
                if section == .offline {
                    offlineEntry
                } else {
                    Text("暂无内容")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(maxWidth: .infinity, minHeight: 148)
                        .background(MetaSelfStyle.surface, in: HomeStyle.card)
                        .accessibilityIdentifier("play-workflow-section-" + section.rawValue)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 12)
        }
        .metaselfSurface()
        .navigationTitle("全流程")
        .navigationBarTitleDisplayMode(.inline)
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
