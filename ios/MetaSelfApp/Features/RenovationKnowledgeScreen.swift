import SwiftUI

struct RenovationKnowledgeScreen: View {
    @AppStorage private var storedChecks: Data
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    init(scope: String) {
        _storedChecks = AppStorage(wrappedValue: Data(), "renovation.checked.\(scope)")
    }

    private var completed: Binding<Set<String>> {
        Binding {
            (try? JSONDecoder().decode(Set<String>.self, from: storedChecks)) ?? []
        } set: { checks in
            if let data = try? JSONEncoder().encode(checks) {
                storedChecks = data
            }
        }
    }

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomeStyle.gap) {
                searchField
                if term.isEmpty {
                    overview
                    VStack(spacing: 8) {
                        ForEach(RenovationStage.allCases) { stage in
                            NavigationLink {
                                RenovationStageScreen(stage: stage, completed: completed)
                            } label: {
                                RenovationGuideRow(title: stage.title, subtitle: stage.subtitle, symbol: stage.symbol)
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("renovation-stage-\(stage.rawValue)")
                        }
                    }
                } else {
                    RenovationArticleLinks(
                        articles: RenovationArticle.library.filter { $0.matches(term) },
                        completed: completed,
                        showStage: true
                    )
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { searchFocused = false }
        .metaselfSurface()
        .navigationTitle("装修知识")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityHidden(true)
            TextField(
                "搜索装修知识",
                text: $query,
                prompt: Text("搜索闭水、增项、收口…").foregroundStyle(MetaSelfStyle.secondary)
            )
            .focused($searchFocused)
            .submitLabel(.search)
            .onSubmit { searchFocused = false }
            .accessibilityIdentifier("renovation-search")
            if !query.isEmpty {
                Button("清空搜索", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .tactileRecessed(radius: 16)
    }

    private var overview: some View {
        let checks = RenovationArticle.library.flatMap { article in article.checks.map(article.checkID) }
        let count = completed.wrappedValue.intersection(checks).count
        return TactileCard(padding: 16, spacing: 10, ambientGlow: MetaSelfStyle.coral, isElevated: true) {
            TactileSectionHeader(title: "装修阶段", symbol: "list.bullet.clipboard", tint: MetaSelfStyle.coral) {
                Text("已核对 \(count) / \(checks.count) 项")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityIdentifier("renovation-total-progress")
            }
            TactileProgressTrack(fraction: Double(count) / Double(max(checks.count, 1)), tint: MetaSelfStyle.coral)
                .accessibilityHidden(true)
        }
    }
}

private struct RenovationStageScreen: View {
    let stage: RenovationStage
    @Binding var completed: Set<String>

    var body: some View {
        ScrollView {
            RenovationArticleLinks(articles: stage.articles, completed: $completed)
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 12)
        }
        .metaselfSurface()
        .navigationTitle(stage.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct RenovationArticleLinks: View {
    let articles: [RenovationArticle]
    @Binding var completed: Set<String>
    var showStage = false

    var body: some View {
        if articles.isEmpty {
            ContentUnavailableView(
                "没有匹配的知识",
                systemImage: "magnifyingglass",
                description: Text("试试材料、工序或要验收的部位。")
            )
            .accessibilityIdentifier("renovation-search-empty")
        } else {
            VStack(spacing: 8) {
                ForEach(articles) { article in
                    let summary = showStage ? "\(article.stage.title) · \(article.summary)" : article.summary
                    let count = completed.intersection(article.checks.map(article.checkID)).count
                    NavigationLink {
                        RenovationArticleScreen(article: article, completed: $completed)
                    } label: {
                        RenovationGuideRow(
                            title: article.title,
                            subtitle: summary,
                            status: count > 0 ? "已核对 \(count) / \(article.checks.count) 项" : nil
                        )
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("renovation-article-\(article.id)")
                }
            }
        }
    }
}

private struct RenovationGuideRow: View {
    let title: String
    let subtitle: String
    var symbol: String? = nil
    var status: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                HomeGlowIcon(symbol: symbol, tint: MetaSelfStyle.coral, size: 18)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                if let status {
                    Text(status)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 66)
        .foregroundStyle(MetaSelfStyle.ink)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius)
    }
}

private struct RenovationArticleScreen: View {
    let article: RenovationArticle
    @Binding var completed: Set<String>

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomeStyle.gap) {
                TactileCard(ambientGlow: MetaSelfStyle.coral, isElevated: true) {
                    Text(article.title)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(article.summary)
                        .font(.body.weight(.medium))
                    Text(article.guidance)
                        .font(.body)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                TactileCard(spacing: 4) {
                    TactileSectionHeader(title: "现场核对", symbol: "checklist", tint: MetaSelfStyle.coral) {
                        let count = completed.intersection(article.checks.map(article.checkID)).count
                        Text("\(count) / \(article.checks.count) 项")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .accessibilityIdentifier("renovation-article-progress")
                    }
                    ForEach(article.checks) { check in
                        Rectangle()
                            .fill(MetaSelfStyle.border)
                            .frame(height: 1)
                            .accessibilityHidden(true)
                        checkButton(check)
                    }
                }
                if let reference = article.reference, let url = reference.url {
                    Link(destination: url) {
                        Label(reference.title, systemImage: "arrow.up.right")
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .metaselfSurface()
        .navigationTitle(article.stage.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func checkButton(_ check: RenovationArticle.Check) -> some View {
        let id = article.checkID(check)
        let isChecked = completed.contains(id)
        return Button {
            if isChecked { completed.remove(id) }
            else { completed.insert(id) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChecked ? MetaSelfStyle.coral : MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
                Text(check.text)
                    .font(.body)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isChecked ? "已核对" : "待核对")
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityIdentifier("renovation-check-\(id)")
    }
}
