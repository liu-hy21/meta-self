import SwiftUI

struct PlayWorkflowScreen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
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
                Text("暂无内容")
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 148)
                    .background(MetaSelfStyle.surface, in: HomeStyle.card)
                    .accessibilityIdentifier("play-workflow-section-" + section.rawValue)
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 12)
        }
        .metaselfSurface()
        .navigationTitle("全流程")
        .navigationBarTitleDisplayMode(.inline)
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
