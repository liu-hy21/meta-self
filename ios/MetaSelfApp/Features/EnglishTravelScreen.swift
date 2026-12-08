import MetaSelfCore
import SwiftUI

struct EnglishTravelScreen: View {
    private let scenes = Result { try EnglishTravelScene.catalog() }

    var body: some View {
        Group {
            switch scenes {
            case .success(let scenes) where !scenes.isEmpty:
                List(scenes) { scene in
                    NavigationLink {
                        EnglishTravelDialogueScreen(scene: scene)
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: sceneSymbol(scene.id))
                                .font(.body.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.accent)
                                .frame(width: 40, height: 40)
                                .background(MetaSelfStyle.highlight, in: .rect(cornerRadius: 12))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(scene.title).font(.headline)
                                Text(scene.subtitle).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(minHeight: 52, alignment: .leading)
                    }
                    .listRowBackground(MetaSelfStyle.surface)
                }.metaselfSurface()
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            default:
                ContentUnavailableView("无法载入旅行口语", systemImage: "text.bubble")
            }
        }
        .background(MetaSelfStyle.background)
        .navigationTitle("旅行场景口语")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sceneSymbol(_ id: String) -> String {
        switch id {
        case "hotel": "bed.double"
        case "mango": "bag"
        case "reservation": "calendar.badge.checkmark"
        case "dining": "fork.knife"
        case "lv": "wallet.bifold"
        case "chanel": "paintpalette"
        default: "bubble.left.and.bubble.right"
        }
    }
}

private struct EnglishTravelDialogueScreen: View {
    let scene: EnglishTravelScene
    @State private var topicID: String?

    private var topic: EnglishTravelScene.Topic? {
        scene.topics.first { $0.id == topicID } ?? scene.topics.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if scene.topics.count > 1 { topicStrip }
            ScrollView {
                if let topic {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        Text(topic.title).font(.headline).accessibilityAddTraits(.isHeader)
                        ForEach(Array(topic.phrases.enumerated()), id: \.offset) { _, phrase in
                            phraseBubble(phrase)
                        }
                    }
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
            }
            .id(topic?.id)
        }
        .background(MetaSelfStyle.background)
        .navigationTitle(scene.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var topicStrip: some View {
        let current = topic?.id ?? scene.topics.first?.id ?? ""
        return TactileSlidingTabs(
            options: scene.topics.map(\.id),
            selection: current,
            title: { id in scene.topics.first { $0.id == id }?.title ?? "" },
            dotColor: { _ in MetaSelfStyle.violet },
            identifier: { "english-topic-" + $0 },
            compact: true,
            scrollable: true
        ) { topicID = $0 }
    }

    private func phraseBubble(_ phrase: EnglishTravelScene.Topic.Phrase) -> some View {
        let staff = phrase.role == .staff
        return VStack(alignment: .leading, spacing: 6) {
            Text(staff ? "对方" : "我")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(phrase.en).font(.body.weight(.medium))
            Text(phrase.zh).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(staff ? MetaSelfStyle.surface : MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 14))
        .frame(maxWidth: .infinity, alignment: staff ? .leading : .trailing)
        .accessibilityElement(children: .combine)
        .textSelection(.enabled)
    }
}
