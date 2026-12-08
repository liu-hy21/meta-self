import MetaSelfCore
import SwiftUI
import UniformTypeIdentifiers

enum LedgerStyle {
    static let background = MetaSelfStyle.background
    static let ink = MetaSelfStyle.ink
    static let secondary = MetaSelfStyle.secondary
    static let savings = MetaSelfStyle.mint
    static let spending = MetaSelfStyle.amber
    static let hero = MetaSelfStyle.featuredSurface
    static let onHero = MetaSelfStyle.ink
}

enum LedgerDates {
    static var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return result
    }
    private static var style: Date.ISO8601FormatStyle {
        .init(timeZone: calendar.timeZone).year().month().day().dateSeparator(.dash)
    }
    static func day(_ date: Date) -> String { date.formatted(style) }
    static func date(_ day: String) -> Date? { try? style.parse(day) }
    static func prefix(_ date: Date, annual: Bool = false) -> String {
        String(day(date).prefix(annual ? 4 : 7))
    }
    static func label(_ date: Date, annual: Bool = false) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        let year = parts.year ?? 0
        return annual ? "\(year)年" : "\(year)年\(parts.month ?? 1)月"
    }
    static func monthStart(_ date: Date) -> Date { calendar.dateInterval(of: .month, for: date)?.start ?? date }
    static func shift(_ date: Date, _ count: Int, annual: Bool) -> Date {
        calendar.date(byAdding: annual ? .year : .month, value: count, to: monthStart(date)) ?? date
    }
}

func ledgerMoney(_ minor: Int, visible: Bool) -> String {
    guard visible else { return "••••" }
    return (Decimal(minor) / 100).formatted(.currency(code: "CNY").locale(Locale(identifier: "zh_CN")))
}

func ledgerPercent(_ ratio: Double) -> String {
    ratio.formatted(.percent.precision(.fractionLength(0...1)))
}

struct LedgerCard<Content: View>: View {
    var dark = false
    var accent: Color? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        TactileCard(
            radius: 20,
            padding: 20,
            spacing: 14,
            ambientGlow: accent ?? (dark ? LedgerStyle.savings : nil),
            glowRadius: dark ? 155 : 120,
            isElevated: dark,
            showDotGrid: dark
        ) {
            content()
        }
    }
}

struct LedgerMetric: View {
    let title: String
    let value: String
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline)
            Text(value)
                .font(large ? .system(.largeTitle, design: .default, weight: .semibold) : .title3.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
struct FinanceLedgerScreen<Header: View, History: View>: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize
    let visible: Bool
    @ViewBuilder let header: () -> Header
    @ViewBuilder let history: () -> History
    @State private var ledger: FinanceLedger?
    @State private var error: String?
    @State private var tab = Section.home
    @State private var editor: LedgerEditorRequest?
    @State private var opening = false
    @State private var importer = false
    @State private var exporter = false
    @State private var document: LedgerBackupDocument?
    @State private var stagedBackup: LedgerBackup?
    @State private var confirmingImport = false
    @State private var notices: String?
    @State private var savingImport = false
    @State private var revision = 0

    private enum Section: String, CaseIterable {
        case home = "首页", bills = "账单", analytics = "统计", assets = "资产"
        var symbol: String {
            switch self {
            case .home: "house"
            case .bills: "list.bullet.rectangle"
            case .analytics: "chart.bar"
            case .assets: "creditcard"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if Header.self != EmptyView.self {
                header().padding(.horizontal, HomeStyle.gutter).padding(.vertical, 10)
            }
            if let ledger {
                content(ledger).id(tab)
                    .safeAreaInset(edge: .bottom, spacing: 0) { navigation }
            } else if let error {
                ContentUnavailableView {
                    Label("账本暂不可用", systemImage: "book.closed")
                } description: {
                    Text(error)
                } actions: {
                    Button("重试") { Task { await load() } }
                }
                .frame(maxHeight: .infinity)
            } else {
                ProgressView("正在载入账本").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(LedgerStyle.background)
        .foregroundStyle(LedgerStyle.ink)
        .tint(LedgerStyle.savings)
        .task(id: session.dataRevision) { await load() }
        .sheet(item: $editor) { request in
            if let ledger { FinanceLedgerEditor(request: request, ledger: ledger, save: change) }
        }
        .sheet(isPresented: $opening) {
            if let ledger { LedgerOpeningEditor(existing: ledger.opening, save: change) }
        }
        .fileExporter(isPresented: $exporter, document: document, contentType: .json,
                      defaultFilename: "半存账本-\(LedgerDates.day(.now))") { result in
            if case .failure(let error) = result { notices = appErrorMessage(error) }
        }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 4_000_000 else { throw LedgerError.tooLarge }
                let data = try Data(contentsOf: url)
                do { stagedBackup = try JSONDecoder().decode(LedgerBackup.self, from: data) }
                catch { throw LedgerError.invalidBackup }
                confirmingImport = true
            } catch { notices = appErrorMessage(error) }
        }
        .confirmationDialog("导入备份", isPresented: $confirmingImport, titleVisibility: .visible) {
            Button("合并到账本") {
                guard let stagedBackup else { return }
                savingImport = true
                Task {
                    defer { savingImport = false; self.stagedBackup = nil }
                    do {
                        try await change(.restore(stagedBackup))
                        notices = "备份已合并到账本。"
                    } catch { notices = appErrorMessage(error) }
                }
            }
            Button("取消", role: .cancel) { stagedBackup = nil }
        } message: {
            Text("导入 \(stagedBackup?.entries.count ?? 0) 笔流水，完全相同的记录只保留一份。")
        }
        .alert("半存账本", isPresented: Binding(get: { notices != nil }, set: { if !$0 { notices = nil } })) {
            Button("好") { notices = nil }
        } message: {
            Text(notices ?? "")
        }
    }

    @ViewBuilder
    private func content(_ ledger: FinanceLedger) -> some View {
        switch tab {
        case .home: page { home(ledger) }
        case .bills: LedgerBills(ledger: ledger, visible: visible, edit: edit)
        case .analytics: LedgerAnalytics(ledger: ledger, visible: visible, edit: edit)
        case .assets: page { assets(ledger) }
        }
    }

    private var navigation: some View {
        HStack(spacing: 4) {
            tabButton(.home)
            tabButton(.bills)
            Button {
                editor = .init()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(LedgerStyle.ink)
                    .frame(width: 46, height: 46)
                    .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 23, ambientGlow: LedgerStyle.savings, glowRadius: 42, isElevated: true)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .accessibilityLabel("记账")
            .accessibilityIdentifier("ledger-add")
            tabButton(.analytics)
            tabButton(.assets)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .tactileGlassChrome(in: Capsule())
        .padding(.horizontal, HomeStyle.gutter)
        .padding(.bottom, 6)
    }

    private func tabButton(_ section: Section) -> some View {
        Button { tab = section } label: {
            VStack(spacing: 4) {
                Image(systemName: section.symbol).font(.system(size: 17, weight: .medium))
                    .accessibilityHidden(true)
                Text(section.rawValue).font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(tab == section ? LedgerStyle.savings : LedgerStyle.secondary)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(tab == section ? .isSelected : [])
        .accessibilityIdentifier("ledger-tab-" + section.rawValue)
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16, content: content)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
        }
        .refreshable { await session.synchronize(); await load() }
    }

    private func home(_ ledger: FinanceLedger) -> some View {
        let month = ledger.totals(for: LedgerDates.prefix(.now))
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("半存账本").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(LedgerDates.label(.now)).font(.subheadline).foregroundStyle(LedgerStyle.secondary)
                }
                Spacer()
                NavigationLink(destination: history) {
                    Image(systemName: "archivebox").font(.body.weight(.medium))
                        .frame(width: 44, height: 44)
                        .background(MetaSelfStyle.surface, in: Circle())
                }
                .accessibilityLabel("历史大额消费")
            }
            LedgerCard(dark: true) {
                LedgerMetric(title: "工资卡实际余额", value: amount(ledger.salaryBalance), large: true)
                metrics {
                    LedgerMetric(title: "本月收入", value: amount(month.income))
                    LedgerMetric(title: "本月支出", value: amount(month.expenses))
                }
            }
            LedgerCard(accent: LedgerStyle.savings) {
                LedgerMetric(title: "绝对储蓄卡累计余额", value: amount(ledger.savingsBalance), large: true)
                if month.target > 0 {
                    LabeledContent("本月储蓄目标", value: amount(month.target)).monospacedDigit()
                    if visible, let progress = month.savingsProgress {
                        TactileProgressTrack(fraction: min(1, progress), tint: LedgerStyle.savings, height: 7)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("储蓄进度")
                            .accessibilityValue(ledgerPercent(progress))
                    }
                    if month.savingsGap > 0 {
                        Button {
                            editor = .init(type: .transfer, amountMinor: month.savingsGap)
                        } label: {
                            Text("确认实际转账")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LedgerStyle.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 22, isElevated: true)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("ledger-confirm-savings")
                    } else {
                        Label("本月储蓄目标已达成", systemImage: "checkmark.circle.fill").foregroundStyle(LedgerStyle.savings)
                    }
                } else {
                    Text("记入工资后生成本月储蓄目标。").font(.subheadline).foregroundStyle(LedgerStyle.secondary)
                }
            }
            LedgerCard(accent: LedgerStyle.spending) {
                LedgerMetric(title: "当月剩余消费预算", value: amount(month.remaining), large: true)
                if let progress = month.budgetProgress, visible {
                    TactileProgressTrack(fraction: min(1, max(0, progress)), tint: LedgerStyle.spending, height: 7)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("预算使用率")
                        .accessibilityValue(ledgerPercent(progress))
                }
                metrics {
                    LedgerMetric(title: "当月消费额度", value: amount(month.budget))
                    LedgerMetric(title: "已使用", value: visible ? month.budgetProgress.map(ledgerPercent) ?? "—" : "••••")
                }
            }
            LedgerCard {
                HStack {
                    Text("最近账单").font(.headline)
                    Spacer()
                    Button("查看全部") { tab = .bills }.frame(minHeight: 44)
                }
                if ledger.entries.isEmpty {
                    Text("暂无账单").font(.subheadline).foregroundStyle(LedgerStyle.secondary)
                }
                ForEach(ledger.recentFirst.prefix(3)) { entry in
                    LedgerRow(entry: entry, visible: visible, showsDate: true) { edit(entry) }
                }
            }
        }
    }

    private func assets(_ ledger: FinanceLedger) -> some View {
        let year = ledger.totals(for: LedgerDates.prefix(.now, annual: true))
        let months = (1...12).map { month in
            ledger.totals(for: LedgerDates.prefix(.now, annual: true) + String(format: "-%02d", month))
        }
        let annualTarget = months.reduce(0) { $0 + $1.target }
        return VStack(alignment: .leading, spacing: 16) {
            LedgerCard(dark: true) {
                LedgerMetric(title: "个人总资产", value: amount(ledger.salaryBalance + ledger.savingsBalance), large: true)
                metrics {
                    LedgerMetric(title: "工资卡", value: amount(ledger.salaryBalance))
                    LedgerMetric(title: "绝对储蓄卡", value: amount(ledger.savingsBalance))
                }
            }
            LedgerSavingsTrend(ledger: ledger, visible: visible)
            LedgerCard {
                Text("年度储蓄").font(.headline)
                LabeledContent("年度新增储蓄", value: amount(year.saved))
                LabeledContent("年度工资收入", value: amount(year.wage))
                LabeledContent("储蓄目标比例", value: "50%")
                LabeledContent("强制储蓄达成率", value: !visible ? "••••" : (
                    annualTarget > 0 ? ledgerPercent(Double(year.saved) / Double(annualTarget)) : "—"
                ))
            }
            LedgerCard {
                Text("账本设置").font(.headline)
                Button("设置期初余额", systemImage: "creditcard") { opening = true }.frame(minHeight: 44)
                Button("导出备份", systemImage: "square.and.arrow.up") {
                    document = LedgerBackupDocument(backup: ledger.backup)
                    exporter = true
                }.frame(minHeight: 44)
                Button("导入备份", systemImage: "square.and.arrow.down") { importer = true }
                    .frame(minHeight: 44).disabled(savingImport)
            }
        }
    }

    private func metrics<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout { content() }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func edit(_ entry: LedgerEntry) { editor = .init(existing: entry) }
    private func amount(_ minor: Int) -> String { ledgerMoney(minor, visible: visible) }

    private func load() async {
        let started = revision
        do {
            let loaded = try await session.authorized { try await $0.financeLedger(accessToken: $1) }
            guard !Task.isCancelled, revision == started else { return }
            ledger = loaded
            error = nil
        } catch {
            if !Task.isCancelled && revision == started { self.error = appErrorMessage(error) }
        }
    }

    private func change(_ operation: LedgerChange) async throws {
        let saved = try await session.authorized { try await $0.changeFinanceLedger(operation, accessToken: $1) }
        revision += 1
        ledger = saved
    }
}

struct LedgerRow: View {
    let entry: LedgerEntry
    let visible: Bool
    var showsDate = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LabeledContent {
                Text(displayAmount).monospacedDigit().font(.subheadline.weight(.semibold))
                    .foregroundStyle(entry.type == .expense && entry.refundOf == nil ? LedgerStyle.ink : LedgerStyle.savings)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title).font(.subheadline.weight(.semibold))
                    Text(metadata).font(.caption).foregroundStyle(LedgerStyle.secondary)
                }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ledger-entry-" + entry.id.uuidString)
    }

    private var displayAmount: String {
        guard visible else { return "••••" }
        if entry.type == .transfer { return ledgerMoney(entry.amountMinor, visible: true) }
        return (entry.type == .expense && entry.refundOf == nil ? "−" : "+") + ledgerMoney(entry.amountMinor, visible: true)
    }

    private var metadata: String {
        let tag = entry.type == .transfer ? "工资卡 → 绝对储蓄卡" :
            (entry.category?.title ?? (entry.isSalary ? "工资" : "工资卡")) + (entry.refundOf == nil ? "" : " · 退款")
        return showsDate ? "\(entry.day) · " + tag : tag
    }
}

struct LedgerBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let backup: LedgerBackup

    init(backup: LedgerBackup) { self.backup = backup }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw LedgerError.invalidBackup }
        backup = try JSONDecoder().decode(LedgerBackup.self, from: bytes)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(backup))
    }
}
