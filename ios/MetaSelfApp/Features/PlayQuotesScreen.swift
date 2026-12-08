import MetaSelfCore
import SwiftUI

@MainActor
struct PlayQuotesScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var readingTransition
    @State private var category = PlayQuoteCategory.wangChuan
    @State private var quotes: [PlayQuote]?
    @State private var adding: PlayQuoteCategory?
    @State private var error: String?
    @State private var revision = 0

    private var availableCategories: [PlayQuoteCategory] {
        session.showsPrivateDetails ? PlayQuoteCategory.allCases : [.wangChuan, .other]
    }

    private var activeCategory: PlayQuoteCategory {
        availableCategories.contains(category) ? category : .wangChuan
    }

    private var visible: [PlayQuote] { quotes?.filter { $0.category == activeCategory } ?? [] }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                categoryPicker
                if !session.isNetworkAvailable {
                    Label("离线 · 修改会在联网后同步", systemImage: "wifi.slash")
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
                if !visible.isEmpty {
                    ForEach(visible) { quote in
                        quoteLink(quote)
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
        .background { QuotePalette.canvas.ignoresSafeArea() }
        .tint(QuotePalette.accent)
        .navigationTitle("名言")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if quotes == nil || !visible.isEmpty {
                    Button(activeCategory.addTitle, systemImage: "plus") { adding = activeCategory }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("play-quote-add")
                }
            }
        }
        .sheet(item: $adding) { group in
            PlayQuoteEditor(category: group) { text, author, day in
                _ = try await save(group, existing: nil, text: text, author: author, day: day)
            }
        }
        .task(id: session.dataRevision) { await load() }
        .onChange(of: session.showsPrivateDetails) { _, open in
            if !open && !availableCategories.contains(category) {
                category = .wangChuan
            }
        }
        .refreshable {
            await session.synchronize()
            await load()
        }
    }

    private var categoryPicker: some View {
        TactileSlidingTabs(
            options: availableCategories,
            selection: activeCategory,
            title: { $0.title },
            dotColor: { _ in MetaSelfStyle.mint },
            identifier: { "play-quote-group-" + $0.rawValue },
            compact: true
        ) { category = $0 }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "quote.opening")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(QuotePalette.accent)
                .accessibilityHidden(true)
            Text("还没有\(category.entryTitle)").font(.headline)
            Button(category.addTitle, systemImage: "plus") { adding = category }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("play-quote-add")
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background { QuoteGlass(cornerRadius: 22) }
    }

    private func quoteLink(_ quote: PlayQuote) -> some View {
        NavigationLink {
            PlayQuoteDetail(quote: quote) { current, text, author, day in
                try await save(current.category, existing: current, text: text, author: author, day: day)
            }
            .metaselfZoomDestination(id: quote.id, namespace: readingTransition, enabled: !reduceMotion)
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(quote.text)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .lineSpacing(4)
                        .lineLimit(dynamicType.isAccessibilitySize ? nil : 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let date = quote.summaryDateLabel {
                        Text(date)
                            .accessibilityIdentifier("play-quote-summary-date")
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    } else if let attribution = quote.attribution {
                        Text(attribution)
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(QuotePalette.accent)
                    .accessibilityHidden(true)
            }
            .padding(18)
            .frame(minHeight: 68)
            .background { QuoteGlass(cornerRadius: 22) }
            .contentShape(.rect(cornerRadius: 22))
        }
        .metaselfZoomSource(id: quote.id, namespace: readingTransition, enabled: !reduceMotion)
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

    private func save(
        _ category: PlayQuoteCategory, existing: PlayQuote?, text: String, author: String?, day: String?
    ) async throws -> PlayQuote {
        let saved = try await session.authorized { api, token in
            if let existing {
                return try await api.updatePlayQuote(existing, text: text, author: author, summaryDay: day, accessToken: token)
            }
            return try await api.addPlayQuote(category: category, text: text, author: author, summaryDay: day, accessToken: token)
        }
        revision += 1
        var updated = quotes ?? []
        if let index = updated.firstIndex(where: { $0.id == saved.id }) {
            updated[index] = saved
        } else {
            updated.insert(saved, at: 0)
        }
        quotes = updated
        error = nil
        return saved
    }
}

private struct PlayQuoteDetail: View {
    @State private var quote: PlayQuote
    @State private var editing = false
    let onSave: (PlayQuote, String, String?, String?) async throws -> PlayQuote

    init(quote: PlayQuote, onSave: @escaping (PlayQuote, String, String?, String?) async throws -> PlayQuote) {
        _quote = State(initialValue: quote)
        self.onSave = onSave
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let date = quote.summaryDateLabel {
                    Text(date)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(QuotePalette.accent)
                        .monospacedDigit()
                        .accessibilityIdentifier("play-quote-detail-summary-date")
                }
                Text(quote.text)
                    .font(.system(.title3, design: .serif))
                    .lineSpacing(7)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("play-quote-detail-text")
                if let attribution = quote.attribution {
                    Text(attribution)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MetaSelfStyle.surface, in: HomeStyle.card)
            .overlay { HomeStyle.card.strokeBorder(MetaSelfStyle.border).allowsHitTesting(false) }
            .padding(20)
        }
        .background { QuotePalette.canvas.ignoresSafeArea() }
        .tint(QuotePalette.accent)
        .navigationTitle(quote.category.entryTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { editing = true }
                    .accessibilityIdentifier("play-quote-edit")
            }
        }
        .sheet(isPresented: $editing) {
            PlayQuoteEditor(category: quote.category, existing: quote) { text, author, day in
                quote = try await onSave(quote, text, author, day)
            }
            .presentationDragIndicator(.visible)
        }
    }
}

@MainActor
private struct PlayQuoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var bodyFocused: Bool
    @State private var text: String
    @State private var author: String
    @State private var date: Date
    @State private var error: String?
    @State private var busy = false
    @State private var confirmingDiscard = false
    let category: PlayQuoteCategory
    let existing: PlayQuote?
    let onSave: (String, String?, String?) async throws -> Void
    private let initialDate: Date

    init(
        category: PlayQuoteCategory, existing: PlayQuote? = nil,
        onSave: @escaping (String, String?, String?) async throws -> Void
    ) {
        self.category = category
        self.existing = existing
        self.onSave = onSave
        let storedDate = existing?.summaryDay.flatMap { try? Self.dayFormat.parse($0) }
        let initialDate = storedDate ?? existing?.createdAt ?? .now
        self.initialDate = initialDate
        _date = State(initialValue: initialDate)
        _text = State(initialValue: existing?.text ?? "")
        _author = State(initialValue: existing?.author ?? "")
    }

    private static var dayFormat: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash)
    }

    private var bodyText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var authorName: String { author.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dateChanged: Bool { category == .own && !Calendar.current.isDate(date, inSameDayAs: initialDate) }
    private var isDirty: Bool {
        text != (existing?.text ?? "") || author != (existing?.author ?? "") || dateChanged
    }
    private var withinLimits: Bool {
        bodyText.utf16.count <= PlayQuote.textLimit && authorName.utf16.count <= PlayQuote.authorLimit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(category.title) {
                    if category == .own {
                        DatePicker("总结日期", selection: $date, displayedComponents: .date)
                            .environment(\.calendar, Calendar(identifier: .gregorian))
                            .accessibilityIdentifier("play-quote-date")
                    }
                    TextField(category.bodyPrompt, text: $text, axis: .vertical)
                        .font(.system(.body, design: .serif))
                        .lineLimit(5...12)
                        .focused($bodyFocused)
                        .accessibilityIdentifier("play-quote-text")
                    if category == .other {
                        TextField("作者（选填）", text: $author)
                            .accessibilityIdentifier("play-quote-author")
                    }
                }
                .metaselfRowSurface()
                if !withinLimits {
                    Text(category == .other ? "正文最多 2,000 字符，作者最多 120 字符。" : "正文最多 2,000 字符。")
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error { Text(error).foregroundStyle(MetaSelfStyle.secondary) }
            }
            .defaultFocus($bodyFocused, existing == nil && category == .own)
            .scrollDismissesKeyboard(.interactively)
            .metaselfSurface()
            .disabled(busy)
            .navigationTitle(existing == nil ? category.addTitle : "编辑" + category.entryTitle)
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
                        .disabled(busy || bodyText.isEmpty || !withinLimits || (existing != nil && !isDirty))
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
            let day = category == .own && (existing == nil || dateChanged) ? date.formatted(Self.dayFormat) : nil
            try await onSave(bodyText, authorName.isEmpty ? nil : authorName, day)
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}

private extension PlayQuote {
    var summaryDateLabel: String? {
        guard category == .own else { return nil }
        return summaryDay ?? "记录于 " + createdAt.formatted(.dateTime.year().month().day())
    }

    var attribution: String? {
        switch category {
        case .wangChuan: category.title
        case .other: author
        case .own, .judgment: nil
        }
    }
}

private extension PlayQuoteCategory {
    var title: String {
        switch self {
        case .wangChuan: "硅谷王川"
        case .other: "其他"
        case .own: "自己"
        case .judgment: "判断"
        }
    }

    var entryTitle: String {
        switch self {
        case .own: "总结"
        case .judgment: "判断"
        case .wangChuan, .other: "名言"
        }
    }
    var addTitle: String { "新增\(entryTitle)" }

    var bodyPrompt: String {
        switch self {
        case .own: "写下你的总结"
        case .judgment: "写下你的判断"
        case .wangChuan, .other: "名言正文"
        }
    }

}

private enum QuotePalette {
    static let accent = MetaSelfStyle.mint
    static let selection = MetaSelfStyle.highlight
    static let selectedInk = MetaSelfStyle.ink
    static let canvas = LinearGradient(
        colors: [MetaSelfStyle.background, MetaSelfStyle.background],
        startPoint: .top, endPoint: .bottomTrailing
    )
}

private struct QuoteGlass: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let dark = colorScheme == .dark
        Group {
            if reduceTransparency || contrast == .increased {
                shape.fill(MetaSelfStyle.surface)
            } else {
                shape.fill(.regularMaterial)
                    .overlay {
                        shape.fill(.linearGradient(
                            colors: [.white.opacity(dark ? 0.09 : 0.65), .white.opacity(dark ? 0.03 : 0.18)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                    }
            }
        }
        .overlay {
            shape.strokeBorder(contrast == .increased ? MetaSelfStyle.secondary : .white.opacity(dark ? 0.16 : 0.9))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
