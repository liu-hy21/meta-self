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
                        VStack(alignment: .leading, spacing: 5) {
                            Text(scene.title).font(.headline)
                            Text(scene.subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 36, alignment: .leading)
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
    }
}

private struct EnglishTravelDialogueScreen: View {
    let scene: EnglishTravelScene
    @State private var topicID: String?

    private var topic: EnglishTravelScene.Topic? {
        scene.topics.first { $0.id == topicID } ?? scene.topics.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if scene.topics.count > 1 {
                    Menu {
                        ForEach(scene.topics) { item in
                            Button {
                                topicID = item.id
                            } label: {
                                if item.id == topic?.id {
                                    Label(item.title, systemImage: "checkmark")
                                } else {
                                    Text(item.title)
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text("话题").foregroundStyle(.secondary)
                            Spacer(minLength: 12)
                            if let topic { Text(topic.title).fontWeight(.semibold) }
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityLabel("话题")
                    .accessibilityValue(topic?.title ?? "")
                }

                if let topic {
                    if scene.topics.count <= 1 {
                        Text(topic.title).font(.headline).accessibilityAddTraits(.isHeader)
                    }
                    ForEach(Array(topic.phrases.enumerated()), id: \.offset) { _, phrase in
                        phraseBubble(phrase)
                    }
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(MetaSelfStyle.background)
        .navigationTitle(scene.title)
        .navigationBarTitleDisplayMode(.inline)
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
