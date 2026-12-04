import MetaSelfCore
import SwiftUI

@MainActor
struct PlayQuotesScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var category = PlayQuoteCategory.wangChuan
    @State private var quotes: [PlayQuote]?
    @State private var adding: PlayQuoteCategory?
    @State private var error: String?
    @State private var revision = 0

    private var visible: [PlayQuote] { quotes?.filter { $0.category == category } ?? [] }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                categoryPicker
                if !session.isNetworkAvailable {
                    Label("离线 · 新增内容会在联网后同步", systemImage: "wifi.slash")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).foregroundStyle(MetaSelfStyle.secondary)
                        Button("重试") { Task { await load() } }
                            .frame(minHeight: 44)
                    }
                    .font(.subheadline)
                }
                if let first = visible.first {
                    quoteLink(first, featured: true)
                    ForEach(visible.dropFirst()) { quote in
                        quoteLink(quote, featured: false)
                    }
                } else if quotes != nil {
                    emptyState
                } else if error == nil {
                    ProgressView("正在载入名言")
                        .frame(maxWidth: .infinity, minHeight: 170)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .metaselfSurface()
        .navigationTitle("名言")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if quotes == nil || !visible.isEmpty {
                    Button("新增名言", systemImage: "plus") { adding = category }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("play-quote-add")
                }
            }
        }
        .sheet(item: $adding) { group in
            PlayQuoteEditor(category: group, onSave: add)
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable {
            await session.synchronize()
            await load()
        }
    }

    private var categoryPicker: some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(PlayQuoteCategory.allCases) { group in
                let selected = category == group
                Button { category = group } label: {
                    Text(group.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? group.tint : MetaSelfStyle.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? group.surface : MetaSelfStyle.surface, in: .rect(cornerRadius: 13))
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: 13).strokeBorder(group.tint.opacity(0.24), lineWidth: 1)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("play-quote-group-" + group.rawValue)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "quote.opening")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(category.tint)
                .accessibilityHidden(true)
            Text("还没有名言").font(.headline)
            Button("新增名言", systemImage: "plus") { adding = category }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("play-quote-add")
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(category.surface, in: .rect(cornerRadius: 24))
    }

    private func quoteLink(_ quote: PlayQuote, featured: Bool) -> some View {
        NavigationLink {
            PlayQuoteDetail(quote: quote)
        } label: {
            VStack(alignment: .leading, spacing: featured ? 13 : 10) {
                if featured {
                    Image(systemName: "quote.opening")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(quote.category.tint)
                        .accessibilityHidden(true)
                }
                Text(quote.text)
                    .font(featured ? .system(.title2, design: .serif).weight(.medium) : .body)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineSpacing(featured ? 6 : 4)
                    .lineLimit(featured ? 6 : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline) {
                    if let attribution = quote.attribution {
                        Text(attribution)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(quote.category.tint)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(featured ? 22 : 18)
            .background(featured ? quote.category.surface : MetaSelfStyle.surface, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("play-quote-" + quote.id)
    }

    private func load() async {
        let started = revision
        error = nil
        do {
            let loaded = try await session.authorized { api, token in
                try await api.playQuotes(accessToken: token)
            }
            if !Task.isCancelled && revision == started { quotes = loaded }
        } catch {
            if !Task.isCancelled && revision == started { self.error = appErrorMessage(error) }
        }
    }

    private func add(_ category: PlayQuoteCategory, _ text: String, _ author: String?) async throws {
        let created = try await session.authorized { api, token in
            try await api.addPlayQuote(category: category, text: text, author: author, accessToken: token)
        }
        revision += 1
        quotes = [created] + (quotes ?? []).filter { $0.id != created.id }
        error = nil
    }
}

private struct PlayQuoteDetail: View {
    let quote: PlayQuote

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "quote.opening")
                    .font(.title.weight(.medium))
                    .foregroundStyle(quote.category.tint)
                    .accessibilityHidden(true)
                Text(quote.text)
                    .font(.system(.title2, design: .serif))
                    .lineSpacing(8)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("play-quote-detail-text")
                if let attribution = quote.attribution {
                    Text(attribution)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(quote.category.tint)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(quote.category.surface, in: .rect(cornerRadius: 24))
            .padding(20)
        }
        .metaselfSurface()
        .navigationTitle("名言")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct PlayQuoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var author = ""
    @State private var error: String?
    @State private var busy = false
    @State private var confirmingDiscard = false
    let category: PlayQuoteCategory
    let onSave: (PlayQuoteCategory, String, String?) async throws -> Void

    private var bodyText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var authorName: String { author.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDirty: Bool { !text.isEmpty || !author.isEmpty }
    private var withinLimits: Bool {
        bodyText.utf16.count <= PlayQuote.textLimit && authorName.utf16.count <= PlayQuote.authorLimit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(category.title) {
                    TextField("名言正文", text: $text, axis: .vertical)
                        .lineLimit(5...12)
                        .accessibilityIdentifier("play-quote-text")
                    if category == .other {
                        TextField("作者（选填）", text: $author)
                            .accessibilityIdentifier("play-quote-author")
                    }
                }
                .metaselfRowSurface()
                if !withinLimits {
                    Text("正文最多 2,000 字符，作者最多 120 字符。")
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error { Text(error).foregroundStyle(MetaSelfStyle.secondary) }
            }
            .metaselfSurface()
            .disabled(busy)
            .navigationTitle("新增名言")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if isDirty { confirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(busy || bodyText.isEmpty || !withinLimits)
                }
            }
            .draftDismissProtection(dirty: isDirty, busy: busy, confirming: $confirmingDiscard) { dismiss() }
        }
    }

    private func save() async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await onSave(category, bodyText, authorName.isEmpty ? nil : authorName)
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}

private extension PlayQuote {
    var attribution: String? { category == .wangChuan ? category.title : author }
}

private extension PlayQuoteCategory {
    var title: String { self == .wangChuan ? "硅谷王川" : "其他" }

    var surface: Color {
        self == .wangChuan ? MetaSelfStyle.adaptive(0xF6EFE2, 0x302A22) : MetaSelfStyle.featuredSurface
    }

    var tint: Color {
        self == .wangChuan ? MetaSelfStyle.adaptive(0x735326, 0xE2C395) : MetaSelfStyle.accent
    }
}
