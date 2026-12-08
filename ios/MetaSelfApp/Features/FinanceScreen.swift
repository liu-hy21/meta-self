import Charts
import MetaSelfCore
import SwiftData
import SwiftUI
import UIKit

@MainActor
struct FinanceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("finance.amounts.visible") private var visible = true
    @State private var workspace: FinanceWorkspace?
    @State private var message: String?
    @State private var notice: String?
    @State private var loading = false
    @State private var year: Int?
    @State private var page = 1
    @State private var showingHoldings = false
    @State private var expense: FinanceExpense?
    @State private var showingExpense = false
    @State private var section = FinanceSection.assets

    private enum FinanceSection: String, CaseIterable, Identifiable {
        case assets = "资产", plans = "计划", expenses = "消费"
        var id: Self { self }
    }

    var body: some View {
        VStack(spacing: 0) {
            sectionPicker
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 10)

            Group {
                if section == .expenses {
                    FinanceLedgerScreen(visible: visible, header: { EmptyView() }, history: { historicalExpenses })
                } else {
                    overview
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transaction { $0.animation = nil }
        }
        .toolbar(section == .expenses ? .hidden : .automatic, for: .tabBar)
        .background(FinancePalette.background)
        .foregroundStyle(FinancePalette.ink)
        .tint(FinancePalette.accent)
        .buttonStyle(.plain)
        .navigationTitle("财商")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(FinancePalette.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(visible ? "隐藏资产金额" : "显示资产金额", systemImage: visible ? "eye" : "eye.slash") { visible.toggle() }
                    .labelStyle(.iconOnly)
                    .accessibilityValue(visible ? "金额已显示" : "金额已隐藏")
            }
        }
        .refreshable { await session.synchronize(); await load() }
        .task(id: session.dataRevision) { await load() }
        .onChange(of: connectivity.isOnline) { _, online in if online { Task { await load() } } }
        .sheet(isPresented: $showingHoldings) {
            if let workspace {
                FinanceHoldingsEditor(holdings: workspace.holdings, layers: workspace.metrics.slices) { fallback in
                    notice = fallback.isEmpty ? nil : fallback.joined(separator: "、") + "暂时沿用了上次缓存价格。"
                    await load()
                }
            }
        }
        .sheet(isPresented: $showingExpense) { FinanceExpenseEditor(expense: expense) { await load() } }
    }

    private var overview: some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                if let notice { FinancePanel(ambientGlow: MetaSelfStyle.amber) { Text(notice).font(.subheadline).foregroundStyle(FinancePalette.secondary) } }
                    if let message {
                        TactileStatusBanner(
                            errorText: message,
                            canRetry: connectivity.isOnline,
                            busy: loading,
                            onRetry: { Task { await load() } }
                        )
                    }
                    if !connectivity.isOnline {
                        TactileStatusBanner(offlineText: "离线 · 显示上次载入的数据")
                    }
                    if let workspace {
                        switch section {
                        case .assets:
                            FinanceAllocation(workspace: workspace, visible: visible)
                            FinanceTrend(workspace: workspace, visible: visible, canEdit: connectivity.isOnline) { showingHoldings = true }
                            FinanceRegionalAssets(workspace: workspace, visible: visible)
                            FinancePanel("工资", ambientGlow: MetaSelfStyle.mint) {
                                LabeledContent("到手工资", value: money(20_000_000, visible: visible))
                                    .monospacedDigit()
                                TactileDashedDivider()
                                LabeledContent("住房公积金", value: money(3_600_000, visible: visible))
                                    .monospacedDigit()
                                TactileDashedDivider()
                                LabeledContent("到手医保", value: money(400_000, visible: visible))
                                    .monospacedDigit()
                                Text("统筹医保账户、社保暂不计入流动资金").font(.footnote).foregroundStyle(FinancePalette.secondary)
                            }
                            FinanceHistory(logs: workspace.logs, visible: visible)
                        case .plans:
                            FinancePanel("买入计划", ambientGlow: MetaSelfStyle.dataPink, showDotGrid: true) {
                                NavigationLink {
                                    FinancePlanScreen(kind: .qqq, plan: workspace.plans.qqq, visible: visible) { await load() }
                                } label: { FinanceNavigationRow(title: "QQQ 买入计划", symbol: "chart.line.uptrend.xyaxis", tint: MetaSelfStyle.dataPink) }
                                TactileDashedDivider()
                                NavigationLink {
                                    FinancePlanScreen(kind: .gold, plan: workspace.plans.gold, visible: visible) { await load() }
                                } label: { FinanceNavigationRow(title: "黄金买入计划", symbol: "square.stack.3d.up", tint: MetaSelfStyle.amber) }
                            }
                            FinancePanel("指标与分析", ambientGlow: MetaSelfStyle.info) {
                                NavigationLink { goldMetrics(workspace) } label: { FinanceNavigationRow(title: "黄金指标", symbol: "chart.bar.xaxis", tint: MetaSelfStyle.amber) }
                                TactileDashedDivider()
                                NavigationLink { FinanceMarketScreen() } label: { FinanceNavigationRow(title: "数据分析", symbol: "chart.xyaxis.line", tint: MetaSelfStyle.info) }
                            }
                        case .expenses:
                            EmptyView()
                        }
                    } else if loading || (message == nil && connectivity.isOnline) {
                        ProgressView("正在载入财商").frame(maxWidth: .infinity, minHeight: 200)
                    }
                }
                .padding(.horizontal, HomeStyle.gutter).padding(.top, 6).padding(.bottom, 36)
        }
        .id(section)
        .scrollIndicators(.hidden)
    }

    private var sectionPicker: some View {
        TactileSlidingTabs(
            options: FinanceSection.allCases,
            selection: section,
            title: { $0.rawValue },
            dotColor: {
                switch $0 {
                case .assets: MetaSelfStyle.dataPink
                case .plans: MetaSelfStyle.info
                case .expenses: MetaSelfStyle.amber
                }
            },
            containerIdentifier: "finance-sections"
        ) { section = $0 }
    }

    private var historicalExpenses: some View {
        ScrollView {
            if let workspace {
                expenseSection(workspace.expenses)
                    .padding(20)
            } else if let message {
                ContentUnavailableView {
                    Label("历史大额消费暂不可用", systemImage: "archivebox")
                } description: {
                    Text(message)
                } actions: {
                    Button("重试") { Task { await load() } }
                }
            } else {
                ProgressView("正在载入历史大额消费")
            }
        }
        .background(FinancePalette.background)
        .navigationTitle("历史大额消费")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
    }

    private func goldMetrics(_ workspace: FinanceWorkspace) -> some View {
        List(workspace.goldMetrics) { item in
            LabeledContent(item.label, value: item.value.formatted(.number.precision(.fractionLength(0))) + " 元/克")
        }.financeSurface()
        .navigationTitle("黄金指标")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func expenseSection(_ expenses: FinanceExpenses) -> some View {
        FinancePanel("历史大额消费", ambientGlow: MetaSelfStyle.amber) {
            Menu {
                Button("全部年份") { select(year: nil, page: 1) }
                ForEach(expenses.years) { option in
                    Button("\(option.year) 年 · \(money(option.totalMinor, visible: visible))") {
                        select(year: option.year, page: 1)
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "calendar").foregroundStyle(MetaSelfStyle.amber).accessibilityHidden(true)
                    Text(expenses.selectedYear.map { "\($0) 年" } ?? "全部年份")
                    Spacer()
                    Image(systemName: "chevron.down").font(.caption).foregroundStyle(FinancePalette.secondary).accessibilityHidden(true)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FinancePalette.ink)
                .padding(.horizontal, 16).frame(minHeight: 46)
                .tactileRecessed(radius: 14)
            }
            .accessibilityLabel("选择年份")
            .accessibilityValue(expenses.selectedYear.map { "\($0) 年" } ?? "全部年份")
            .disabled(loading || !connectivity.isOnline)

            if let total = expenses.selectedYearTotalMinor {
                FinanceExpenseDistribution(items: expenses.selectedYearTypeTotals, total: total, visible: visible)
            }

            Button {
                expense = nil
                showingExpense = true
            } label: {
                Label("新增大额消费", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(FinancePalette.ink)
                    .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 23, isElevated: true)
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .disabled(!connectivity.isOnline)
            if expenses.records.isEmpty {
                Text("暂无消费记录").foregroundStyle(.secondary)
            }
            ForEach(expenses.records) { item in
                Button {
                    expense = item
                    showingExpense = true
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        if dynamicTypeSize.isAccessibilitySize {
                            Text(item.title).font(.subheadline.weight(.medium))
                            Text(money(item.amountMinor, visible: visible)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        } else {
                            LabeledContent(item.title, value: money(item.amountMinor, visible: visible))
                                .font(.subheadline.weight(.medium)).monospacedDigit()
                        }
                        Text("\(item.occurredOn) · \(item.type.label)").font(.caption).foregroundStyle(FinancePalette.secondary)
                    }
                    .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .disabled(!connectivity.isOnline)
                if item.id != expenses.records.last?.id { TactileDashedDivider() }
            }
            if expenses.pageCount > 1 {
                HStack {
                    Button("上一页") { select(year: expenses.selectedYear, page: expenses.page - 1) }
                        .disabled(expenses.page <= 1 || loading || !connectivity.isOnline)
                    Spacer()
                    Text("\(expenses.page) / \(expenses.pageCount)").font(.footnote.monospacedDigit()).foregroundStyle(FinancePalette.secondary)
                    Spacer()
                    Button("下一页") { select(year: expenses.selectedYear, page: expenses.page + 1) }
                        .disabled(expenses.page >= expenses.pageCount || loading || !connectivity.isOnline)
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .tactileRecessed(radius: 16)
            }
            TactileDashedDivider()
            NavigationLink { FinanceExpenseChat(year: expenses.selectedYear) } label: {
                FinanceNavigationRow(title: "历史大额消费 AI 分析", symbol: "bubble.left.and.text.bubble.right", tint: MetaSelfStyle.violet)
            }
        }
    }

    private func select(year: Int?, page: Int) {
        self.year = year
        self.page = page
        Task { await load() }
    }

    private func load() async {
        guard let active = session.active, !loading else { return }
        let sessionID = session.sessionID
        let cache = AppCache(context: modelContext)
        let key = "finance:\(active.scope)"
        let selectedYear = year
        let requestedPage = page
        if workspace == nil { workspace = try? cache.load(FinanceWorkspace.self, scope: key) }

        loading = true
        message = nil
        defer { loading = false }
        do {
            let fresh = try await session.authorized { api, token in
                try await api.finance(year: selectedYear, page: requestedPage, accessToken: token)
            }
            try Task.checkCancellation()
            guard session.sessionID == sessionID else { return }
            workspace = fresh
            try cache.save(fresh, scope: key)
        } catch {
            if !Task.isCancelled, session.sessionID == sessionID { message = financeMessage(error) }
        }
    }
}

private struct FinanceMarketScreen: View {
    enum Tab: String, CaseIterable, Identifiable {
        case signals = "市场信号分析", ai = "AI 分析"
        var id: Self { self }
    }
    @State private var tab = Tab.signals

    var body: some View {
        List {
            TactileSlidingTabs(
                options: Tab.allCases,
                selection: tab,
                title: { $0.rawValue },
                dotColor: { $0 == .signals ? MetaSelfStyle.info : MetaSelfStyle.violet },
                compact: true
            ) { tab = $0 }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            if tab == .signals {
                Section("市场信号分析") {
                    LabeledContent("市场阶段", value: "待接入")
                    LabeledContent("回撤状态", value: "待接入")
                    LabeledContent("趋势确认", value: "待接入")
                }.financeRowSurface()
            } else {
                Section("AI 分析") {
                    Text("AI 报告待生成").foregroundStyle(.secondary)
                    LabeledContent("市场信号分析", value: "待接入")
                    LabeledContent("我的资产结构纯指标", value: "待接入")
                    LabeledContent("五层资产配比与市场阶段研究", value: "待接入")
                }.financeRowSurface()
            }
        }.financeSurface()
        .navigationTitle("数据分析")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct FinanceHoldingsEditor: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.dismiss) private var dismiss
    @AppStorage("finance.amounts.visible") private var visible = true
    let holdings: [FinanceHolding]
    let layers: [FinanceLayer]
    let onSave: ([String]) async -> Void
    private let initialFields: [String: String]
    @State private var confirming = false
    @State private var fields: [String: String]
    @State private var quotes: [String: FinanceQuote] = [:]
    @State private var saving = false
    @State private var loading = true
    @State private var message: String?

    init(holdings: [FinanceHolding], layers: [FinanceLayer], onSave: @escaping ([String]) async -> Void) {
        self.holdings = holdings
        self.layers = layers
        self.onSave = onSave
        let initialFields = Dictionary(uniqueKeysWithValues: holdings.map { item in
            if item.inputKind != "amount", item.quantityMinor == nil, item.amountMinor > 0 { return (item.formKey, "") }
            let value = item.inputKind == "amount" ? item.amountMinor : item.quantityMinor ?? 0
            return (item.formKey, decimalEntry(value))
        })
        self.initialFields = initialFields
        _fields = State(initialValue: initialFields)
    }

    var body: some View {
        NavigationStack {
            Form {
                preview
                if loading { ProgressView("正在更新行情") }
                if let message { Text(message).foregroundStyle(.red) }
                ForEach(["overseas", "domestic"], id: \.self) { region in
                    Section(region == "overseas" ? "海外" : "国内") {
                        ForEach(holdings.filter { $0.region == region }) { item in
                            field(item)
                        }
                    }.financeRowSurface()
                }
            }.financeSurface().disabled(saving)
            .navigationTitle("更新资产")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                    if fields != initialFields { confirming = true } else { dismiss() }
                }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(saving || !connectivity.isOnline || validCount < holdings.count)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button(visible ? "隐藏资产金额" : "显示资产金额") { visible.toggle() }
                }
            }
            .interactiveDismissDisabled(saving || fields != initialFields)
            .confirmationDialog("放弃未保存的资产修改？", isPresented: $confirming, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
            .task { await loadQuotes() }
        }
    }

    private var validCount: Int {
        holdings.filter { baseMinor($0) != nil }.count
    }

    private func baseMinor(_ item: FinanceHolding) -> Double? {
        let input = fields[item.formKey]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let amount = Double(input), amount >= 0, amount.isFinite, amount <= 21_474_836.47 else { return nil }
        return (amount * 100).rounded()
    }

    private func projectedMinor(_ item: FinanceHolding) -> Double {
        guard let amount = baseMinor(item) else { return 0 }
        let price = quotes[item.account]?.priceMinor ?? item.priceMinor
        let native = price.map { (amount * Double($0) / 100).rounded() } ?? amount
        return (native * item.rateToCny).rounded()
    }

    private var preview: some View {
        let values = Dictionary(grouping: holdings, by: { $0.allocationKey ?? "" })
            .mapValues { $0.reduce(0.0) { $0 + projectedMinor($1) } }
        let total = values.values.reduce(0, +)
        let initial = Double(holdings.reduce(0) { $0 + $1.cnyMinor })
        let delta = visible ? ((total - initial) / 100).formatted(.currency(code: "CNY")) : "••••"
        return Section("资产预览") {
            LabeledContent("预览合计", value: visible ? (total / 100).formatted(.currency(code: "CNY")) : "••••")
            LabeledContent("较当前", value: total == initial ? "一致" : delta)
            if visible {
                ForEach(layers) { layer in
                    let ratio = total > 0 ? (values[layer.key] ?? 0) / total : 0
                    LabeledContent(layer.label, value: ratio.formatted(.percent.precision(.fractionLength(0))))
                        .foregroundStyle(.secondary)
                }
            }
            LabeledContent("填写进度", value: "\(validCount) / \(holdings.count)")
        }.financeRowSurface()
    }

    private func field(_ item: FinanceHolding) -> some View {
        let binding = Binding(get: { fields[item.formKey] ?? "" }, set: { fields[item.formKey] = $0 })
        let units = item.inputKind == "amount" ? item.currencyLabel : item.inputKind == "weight" ? "克" : "股"
        let live = quotes[item.account]
        let price = live?.priceMinor ?? item.priceMinor
        let date = live?.day ?? item.priceFetchedAt
        return VStack(alignment: .leading, spacing: 5) {
            Text(item.label).font(.subheadline)
            if visible {
                TextField("\(item.label)（\(units)）", text: binding)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel("\(item.label)（\(units)）")
            } else {
                SecureField("\(item.label)（\(units)）", text: binding)
                    .keyboardType(.decimalPad)
                    .textContentType(nil)
            }
            if let price {
                let cached = (live?.cached == true || live == nil) ? " · 缓存行情" : ""
                Text("行情 \(money(price, currency: item.currency, visible: visible))" + cached)
                    .font(.caption).foregroundStyle(.secondary)
                if let date {
                    Text("行情日期 \(date.prefix(10))").font(.caption).foregroundStyle(.secondary)
                }
                if let amount = Double(fields[item.formKey] ?? ""), amount >= 0, amount.isFinite {
                    let estimate = amount * Double(price) / 100
                    let label = visible ? estimate.formatted(.currency(code: item.currency)) : "••••"
                    Text("估算价值 \(label)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func loadQuotes() async {
        defer { loading = false }
        do {
            let values = try await session.authorized { api, token in
                try await api.financeQuotes(accessToken: token)
            }
            quotes = Dictionary(uniqueKeysWithValues: values.map { ($0.account, $0) })
        } catch {
            if !Task.isCancelled { message = financeMessage(error) }
        }
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        message = nil
        defer { saving = false }
        do {
            let input = fields
            let result = try await session.authorized { api, token in
                try await api.saveFinanceHoldings(input, accessToken: token)
            }
            guard result.ok else {
                switch result.code {
                case "required": message = "请填写全部账户。"
                case "invalid": message = "请填写有效的非负数。"
                case "price-unavailable": message = "行情暂不可用：" + (result.assets ?? []).joined(separator: "、")
                default: message = "资产未能保存，请重试。"
                }
                return
            }
            await onSave(result.fallbackAssets ?? [])
            dismiss()
        } catch {
            message = financeMessage(error)
        }
    }
}

@MainActor
private struct FinancePlanScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    let kind: FinancePlanKind
    let visible: Bool
    let onSave: () async -> Void
    @State private var plan: FinancePlan?
    @State private var draft: FinancePlanDraft
    @State private var saving = false
    @State private var message: String?

    init(kind: FinancePlanKind, plan: FinancePlan?, visible: Bool, onSave: @escaping () async -> Void) {
        self.kind = kind
        self.visible = visible
        self.onSave = onSave
        _plan = State(initialValue: plan)
        _draft = State(initialValue: FinancePlanDraft(plan: plan))
    }

    private var isGold: Bool { kind == .gold }
    private var currency: String { isGold ? "CNY" : "USD" }

    var body: some View {
        Form {
            Section("买入条件") {
                entry("高点价格", value: $draft.highPrice)
                entry("第一档回撤（%）", value: $draft.firstDrawdownPct)
                entry("第五档回撤（%）", value: $draft.fifthDrawdownPct)
                entry("投入现金", value: $draft.cash, sensitive: true)
                Button(saving ? "保存中" : "分析") { Task { await analyze() } }
                    .disabled(saving || !connectivity.isOnline)
                if let message { Text(message).foregroundStyle(.red) }
            }.financeRowSurface()
            if let plan {
                Section("分批买入") {
                    ForEach(Array(plan.rows.enumerated()), id: \.offset) { index, row in
                        VStack(alignment: .leading, spacing: 5) {
                            Text("第 \(index + 1) 档 · " + pct(row.drawdown / 100)).font(.headline)
                            LabeledContent("触发价格", value: planMoney(row.triggerPrice))
                            LabeledContent("买入比例", value: pct(row.allocation))
                            LabeledContent(isGold ? "买入克数" : "买入股数", value: visible ? row.shares.formatted(.number.precision(.fractionLength(isGold ? 2 : 0))) : "••••")
                            LabeledContent("本档买入", value: money(row.amountMinor, currency: currency, visible: visible))
                            if !isGold {
                                Text("约 " + money(Int((Double(row.amountMinor) * 7.4).rounded()), visible: visible))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            LabeledContent("平均成本", value: planMoney(row.averageCost))
                            LabeledContent("到该档时浮亏", value: pct(row.loss))
                        }
                        .padding(.vertical, 4)
                    }
                }.financeRowSurface()
            }
        }.financeSurface()
        .navigationTitle(isGold ? "黄金买入计划" : "QQQ 买入计划")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func planMoney(_ amount: Double) -> String {
        amount.formatted(.currency(code: currency))
    }

    private func entry(_ name: String, value: Binding<String>, sensitive: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.subheadline)
            if sensitive && !visible {
                SecureField("0.00", text: value)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel(name)
            } else {
                TextField("0.00", text: value)
                    .keyboardType(.decimalPad)
                    .accessibilityLabel(name)
            }
        }
    }

    private func analyze() async {
        saving = true
        message = nil
        defer { saving = false }
        do {
            let input = draft
            plan = try await session.authorized { api, token in
                try await api.saveFinancePlan(input, kind: kind, accessToken: token)
            }
            await onSave()
        } catch {
            message = financeMessage(error)
        }
    }
}

private struct FinanceExpenseDistribution: View {
    let items: [FinanceExpenseTypeTotal]
    let total: Int
    let visible: Bool
    @State private var selected: FinanceExpenseType?

    var body: some View {
        let focused = items.first { $0.type == selected }
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent(focused?.type.label ?? "年度合计", value: money(focused?.amountMinor ?? total, visible: visible))
                .font(.headline)
            if visible, total > 0 {
                Chart(items) { item in
                    SectorMark(angle: .value("金额", item.amountMinor), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(color(for: item.type))
                        .opacity(selected == nil || selected == item.type ? 1 : 0.3)
                }
                .frame(height: 135)
                .accessibilityLabel("大额消费类型分布")
            } else if !visible && total > 0 {
                FinancePrivacyPlaceholder().frame(height: 135)
            }
            ForEach(items) { item in
                Button {
                    selected = selected == item.type ? nil : item.type
                } label: {
                    HStack {
                        Circle().fill(color(for: item.type)).frame(width: 8, height: 8)
                        Text(item.type.label)
                        Spacer()
                        if visible {
                            Text(total > 0 ? pct(Double(item.amountMinor) / Double(total)) : "0%")
                            if let status = item.status { Text(status == "over" ? "超限" : "正常") }
                        }
                        Text(money(item.amountMinor, visible: visible))
                    }
                }
                .buttonStyle(.plain)
                .font(.footnote)
            }
        }
    }

    private func color(for type: FinanceExpenseType) -> Color {
        switch type {
        case .travel: FinancePalette.layer("broad")
        case .item: FinancePalette.layer("tech")
        case .outfit: FinancePalette.layer("hedge")
        case .date: FinancePalette.layer("satellite")
        case .medical: FinancePalette.layer("cash")
        case .daily: FinancePalette.secondary
        }
    }
}

@MainActor
private struct FinanceExpenseEditor: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.dismiss) private var dismiss
    let expense: FinanceExpense?
    let onSave: () async -> Void
    private let initialDate: Date
    @State private var confirming = false
    @State private var title: String
    @State private var amount: String
    @State private var date: Date
    @State private var type: FinanceExpenseType
    @State private var saving = false
    @State private var message: String?
    private let calendar = financeCalendar

    init(expense: FinanceExpense?, onSave: @escaping () async -> Void) {
        self.expense = expense
        self.onSave = onSave
        _title = State(initialValue: expense?.title ?? "")
        _amount = State(initialValue: expense.map { decimalEntry($0.amountMinor) } ?? "")
        let initialDate = expense.flatMap { financeDate($0.occurredOn) } ?? Date()
        self.initialDate = initialDate
        _date = State(initialValue: initialDate)
        _type = State(initialValue: expense?.type ?? .item)
    }

    private var changed: Bool {
        title != (expense?.title ?? "") || amount != (expense.map { decimalEntry($0.amountMinor) } ?? "")
            || date != initialDate || type != (expense?.type ?? .item)
    }

    var body: some View {
        NavigationStack {
            Form {
                VStack(alignment: .leading) {
                    Text("事项").font(.subheadline)
                    TextField("事项名称", text: $title)
                }
                VStack(alignment: .leading) {
                    Text("金额（元）").font(.subheadline)
                    TextField("0.00", text: $amount).keyboardType(.decimalPad)
                }
                DatePicker("日期", selection: $date, displayedComponents: .date)
                    .environment(\.timeZone, calendar.timeZone)
                Menu {
                    ForEach(FinanceExpenseType.allCases) { item in
                        Button(item.label) { type = item }
                    }
                } label: { LabeledContent("分类", value: type.label) }
                if let message { Text(message).foregroundStyle(.red) }
            }.financeSurface().disabled(saving)
            .navigationTitle(expense == nil ? "新增大额消费" : "编辑大额消费")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                    if changed { confirming = true } else { dismiss() }
                }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中" : "保存") { Task { await save() } }
                        .disabled(saving || !connectivity.isOnline)
                }
            }
            .interactiveDismissDisabled(saving || changed)
            .confirmationDialog("放弃未保存的消费记录？", isPresented: $confirming, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
    }

    private func save() async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, let value = Double(amount), value.isFinite, value > 0 else {
            message = "请填写事项和有效金额。"
            return
        }
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else { return }
        let input = FinanceExpenseDraft(
            title: cleanTitle, amountYuan: amount, occurredOn: String(format: "%04d-%02d-%02d", year, month, day), type: type
        )
        saving = true
        message = nil
        defer { saving = false }
        do {
            _ = try await session.authorized { api, token in
                try await api.saveFinanceExpense(input, id: expense?.id, accessToken: token)
            }
            await onSave()
            dismiss()
        } catch {
            message = financeMessage(error)
        }
    }
}

@MainActor
private struct FinanceExpenseChat: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    let year: Int?
    @State private var messages: [FinanceChatMessage] = []
    @State private var draft = ""
    @State private var streaming = ""
    @State private var steps: [String] = []
    @State private var pending = false
    @State private var message: String?
    @State private var request: Task<Void, Never>?

    private var hasAnalysis: Bool { messages.contains { $0.role == .assistant } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header control card
                TactileCard(radius: 20, padding: 18, spacing: 12, ambientGlow: MetaSelfStyle.violet, showDotGrid: true) {
                    HStack {
                        HomeGlowIcon(symbol: "sparkles", tint: MetaSelfStyle.violet, size: 17)
                        Text(year.map { "\($0) 年消费分析" } ?? "全部年份消费分析")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(FinancePalette.ink)
                        Spacer()
                        NavigationLink {
                            FinanceModelSettingsScreen()
                        } label: {
                            Label("模型设置", systemImage: "slider.horizontal.3")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FinancePalette.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .tactileRecessed(radius: 10)
                        }
                        .disabled(pending || !connectivity.isOnline)
                    }

                    Button {
                        start("根据这段时间的消费，直接告诉我下次哪些继续花、哪些减少或暂停，给出具体的取舍规则和依据。", followup: false)
                    } label: {
                        Label(hasAnalysis ? "重新分析" : "开始分析", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FinancePalette.ink)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 23, isElevated: true)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .disabled(pending || !connectivity.isOnline)
                }

                // Move-style soft chat bubbles
                ForEach(Array(messages.enumerated()), id: \.offset) { _, item in
                    let isUser = item.role == .user
                    HStack {
                        if isUser { Spacer(minLength: 42) }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isUser ? MetaSelfStyle.info : MetaSelfStyle.violet)
                                    .frame(width: 6, height: 6)
                                Text(isUser ? "我" : "AI")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(FinancePalette.secondary)
                            }
                            if item.role == .assistant {
                                Text((try? AttributedString(markdown: item.content, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(item.content))
                                    .font(.body)
                                    .foregroundStyle(FinancePalette.ink)
                                    .textSelection(.enabled)
                            } else {
                                Text(item.content)
                                    .font(.body)
                                    .foregroundStyle(FinancePalette.ink)
                            }
                        }
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .tactileSurface(
                            isUser ? MetaSelfStyle.surfaceElevated : MetaSelfStyle.surface,
                            radius: 18,
                            ambientGlow: isUser ? MetaSelfStyle.info : MetaSelfStyle.violet,
                            glowRadius: 95,
                            isElevated: isUser
                        )
                        if !isUser { Spacer(minLength: 28) }
                    }
                }

                if pending {
                    TactileCard(radius: 18, padding: 14, spacing: 8, ambientGlow: MetaSelfStyle.violet) {
                        if streaming.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView().tint(MetaSelfStyle.violet)
                                Text("分析中").font(.subheadline).foregroundStyle(FinancePalette.secondary)
                            }
                        } else {
                            Text(streaming)
                                .font(.body)
                                .foregroundStyle(FinancePalette.ink)
                                .textSelection(.enabled)
                        }
                    }
                }

                if !steps.isEmpty {
                    Text(steps.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(FinancePalette.secondary)
                        .padding(.horizontal, 4)
                }

                if let message {
                    TactileStatusBanner(errorText: message)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if hasAnalysis {
                HStack(spacing: 10) {
                    TextField("继续提问", text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .foregroundStyle(FinancePalette.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .tactileRecessed(radius: 18)

                    Button {
                        start(draft, followup: true)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(FinancePalette.ink)
                            .frame(width: 44, height: 44)
                            .tactileGlassChrome(in: Circle())
                    }
                    .accessibilityLabel("发送")
                    .disabled(pending || !connectivity.isOnline || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 10)
                .background(FinancePalette.background.opacity(0.92))
            }
        }
        .background(FinancePalette.background)
        .navigationTitle("历史大额消费 AI 分析")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { request?.cancel() }
    }

    private func start(_ rawText: String, followup: Bool) {
        guard !pending else { return }
        let question = String(rawText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard !question.isEmpty else { return }
        let previous = messages
        let history = (followup ? Array(previous.suffix(15)) : []) + [FinanceChatMessage(role: .user, content: question)]
        messages = followup ? previous + [history.last!] : history
        draft = ""
        streaming = ""
        message = nil
        steps = []
        pending = true
        request = Task {
            defer { pending = false; streaming = ""; request = nil }
            do {
                steps = try await session.authorized { api, token in
                    try await api.chatAboutFinance(year: year, history: history, followup: followup, accessToken: token) {
                        streaming += $0
                    }
                }
                messages.append(FinanceChatMessage(role: .assistant, content: streaming))
            } catch {
                messages = previous
                if !Task.isCancelled {
                    if followup { draft = question }
                    message = financeMessage(error)
                }
            }
        }
    }
}

private var financeCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .gmt
    return calendar
}

func financeDate(_ day: String) -> Date? {
    let parts = day.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return financeCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
}

func money(_ minor: Int, currency: String = "CNY", visible: Bool) -> String {
    guard visible else { return "••••" }
    return (Double(minor) / 100).formatted(.currency(code: currency))
}

func decimalEntry(_ minor: Int) -> String {
    (Double(minor) / 100).formatted(.number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never).precision(.fractionLength(2)))
}

func pct(_ ratio: Double) -> String {
    ratio.formatted(.percent.precision(.fractionLength(2)))
}

func financeLayerStatus(_ value: String) -> String {
    switch value { case "below": "低于下限"; case "over": "超限"; default: "正常" }
}

private func financeMessage(_ error: Error) -> String {
    (error as? FinanceIssue)?.message ?? appErrorMessage(error)
}

private struct FinanceHistory: View {
    let logs: [FinanceHoldingLog]
    let visible: Bool

    private struct Group: Identifiable {
        let id: String
        let total: Int
        let moment: String
        var items: [FinanceHoldingLog]
    }

    private var groups: [Group] {
        var groups: [Group] = []
        for log in logs {
            let minute = String(log.createdAt.prefix(16))
            let key = "\(minute)-\(log.totalCnyMinor)"
            if groups.last?.id == key {
                groups[groups.count - 1].items.append(log)
            } else {
                groups.append(Group(id: key, total: log.totalCnyMinor, moment: log.createdAt, items: [log]))
            }
        }
        return groups
    }

    var body: some View {
        let entries = groups
        FinancePanel("变更记录") {
            if entries.isEmpty {
                Text("暂无资产变更记录").foregroundStyle(.secondary)
            } else {
                DisclosureGroup("共 \(entries.count) 次保存") {
                    ForEach(Array(entries.prefix(5).enumerated()), id: \.element.id) { index, group in
                        entry(group, previous: entries.dropFirst(index + 1).first?.total)
                    }
                    if entries.count > 5 {
                        DisclosureGroup("查看更早的 \(entries.count - 5) 次记录") {
                            ForEach(Array(entries.dropFirst(5).enumerated()), id: \.element.id) { index, group in
                                entry(group, previous: entries.dropFirst(index + 6).first?.total)
                            }
                        }
                    }
                }
            }
        }
    }

    private func entry(_ group: Group, previous: Int?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let time = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(group.moment)) ?? (try? Date.ISO8601FormatStyle().parse(group.moment))
            if let time {
                LabeledContent("保存时间", value: time.formatted(.dateTime.year().month().day().hour().minute()))
            }
            LabeledContent("总资产", value: money(group.total, visible: visible))
            if let previous, group.total != previous {
                LabeledContent("较上次", value: money(group.total - previous, visible: visible))
            }
            ForEach(group.items) { item in
                let from = item.previousAmountMinor.map { money($0, currency: item.currency, visible: visible) + " → " } ?? ""
                LabeledContent(item.label, value: from + money(item.newAmountMinor, currency: item.currency, visible: visible))
            }
        }
        .font(.footnote)
    }
}

@MainActor
struct FinanceModelSettingsScreen: View {
    var showsPrivateViewControl = false

    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var draft = FinanceModelDraft()
    @State private var configuration: FinanceModelStatus?
    @State private var models: [String] = []
    @State private var pending = false
    @State private var message: String?
    @State private var error: String?

    var body: some View {
        Form {
            Section("DeepSeek") {
                if let configuration {
                    LabeledContent("连接状态", value: configuration.configured ? configuration.apiKeyMasked : "未配置")
                }
                SecureField("API Key", text: $draft.apiKey)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("API 地址", text: $draft.baseUrl)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("模型名", text: $draft.model)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("获取模型列表") { Task { await listModels() } }
                if !models.isEmpty {
                    Menu {
                        ForEach(models, id: \.self) { item in Button(item) { draft.model = item } }
                    } label: { LabeledContent("选择模型", value: draft.model) }
                }
                Menu {
                    ForEach(["auto", "none", "low", "high", "max"], id: \.self) { effort in
                        Button(effortLabel(effort)) { draft.reasoningEffort = effort }
                    }
                } label: { LabeledContent("思考强度", value: effortLabel(draft.reasoningEffort)) }
                if configuration?.source == "database" {
                    Toggle("清除已保存的 Key", isOn: $draft.clearStoredKey)
                }
                if let message { Text(message).foregroundStyle(.secondary) }
                if let error { Text(error).foregroundStyle(.red) }
                if pending { ProgressView() }
                Button("保存配置") { Task { await save() } }
            }.financeRowSurface()
            .disabled(pending || !connectivity.isOnline)
        }.financeSurface()
        .navigationTitle("模型设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsPrivateViewControl {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        session.togglePrivateDetails()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Image(systemName: session.showsPrivateDetails ? "shield.fill" : "shield")
                            .foregroundStyle(session.showsPrivateDetails ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
                    }
                    .accessibilityLabel("安全模式")
                    .accessibilityValue(session.showsPrivateDetails ? "开放模式" : "隐私模式")
                    .accessibilityAddTraits(session.showsPrivateDetails ? .isSelected : [])
                    .accessibilityIdentifier("model-private-view")
                }
            }
        }
        .task(id: session.dataRevision) { await load() }
    }

    private func effortLabel(_ value: String) -> String {
        switch value {
        case "none": "关闭"
        case "low": "低"
        case "high": "高"
        case "max": "最高"
        default: "自动"
        }
    }

    private func apply(_ status: FinanceModelStatus) {
        configuration = status
        draft.apiKey = ""
        draft.baseUrl = status.baseUrl
        draft.model = status.model
        draft.reasoningEffort = status.reasoningEffort
        draft.clearStoredKey = false
    }

    private func load() async {
        await perform {
            let value = try await session.authorized { api, token in try await api.financeModelStatus(accessToken: token) }
            apply(value)
        }
    }

    private func listModels() async {
        await perform {
            let input = draft
            models = try await session.authorized { api, token in try await api.financeModelChoices(input, accessToken: token) }
            if models.isEmpty { message = "未找到可用模型。" }
        }
    }

    private func save() async {
        await perform {
            let input = draft
            let status = try await session.authorized { api, token in try await api.saveFinanceModel(input, accessToken: token) }
            apply(status)
            message = "配置已保存。"
        }
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !pending else { return }
        pending = true
        message = nil
        error = nil
        defer { pending = false }
        do { try await operation() }
        catch {
            if !Task.isCancelled { self.error = financeMessage(error) }
        }
    }
}
