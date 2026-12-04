import Charts
import MetaSelfCore
import SwiftUI

struct RelationChatScreen: View {
    @Environment(AppSession.self) private var session
    let personId: String
    var messageId: String? = nil
    var initialDay: String? = nil
    @State private var search = ""
    @State private var sender = "all"
    @State private var kind = "all"
    @State private var start = ""
    @State private var end = ""
    @State private var page = 1
    @State private var result: RelationChatPage?
    @State private var loading = false
    @State private var problem: String?
    @State private var showingFilters = false
    @FocusState private var searchFocused: Bool

    private let kinds = [
        ("all", "全部"), ("text", "文字"), ("image", "图片"), ("voice", "语音"), ("video", "视频"),
        ("emoji", "表情"), ("system", "系统"), ("location", "位置"), ("card", "名片"), ("voip", "通话"), ("other", "其他")
    ]

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                  DisclosureGroup("筛选聊天记录", isExpanded: $showingFilters) {
                    TextField("搜索聊天内容", text: $search)
                        .focused($searchFocused)
                    TextField("起始日期（年-月-日）", text: $start)
                    TextField("结束日期（年-月-日）", text: $end)
                    Picker("发送方", selection: $sender) {
                        Text("全部").tag("all")
                        Text("我").tag("self")
                        Text("对方").tag("other")
                    }
                    Picker("类型", selection: $kind) {
                        ForEach(kinds, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    Button("应用筛选") {
                        searchFocused = false
                        showingFilters = false
                        Task { await load(page: 1) }
                    }.disabled(loading)
                    Button("重置筛选") {
                        search = ""
                        start = ""
                        end = ""
                        sender = "all"
                        kind = "all"
                        searchFocused = false
                        showingFilters = false
                        Task { await load(page: 1) }
                    }.disabled(loading)
                  }
                }.metaselfRowSurface()
                if let problem { Text(problem).foregroundStyle(.secondary) }
                if loading { ProgressView("正在读取原文") }
                if let result {
                    if !result.meta.available {
                        Text(result.meta.error ?? "聊天档案不可用")
                    } else {
                        Section("共 \(result.total) 条") {
                            if result.messages.isEmpty { Text("没有符合条件的消息") }
                            ForEach(Array(Set(result.messages.map { String($0.time.prefix(10)) })).sorted(), id: \.self) { day in
                                Text(day).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                ForEach(result.messages.filter { $0.time.hasPrefix(day) }) { message in
                                    RelationMessageRow(message: message).id(message.id)
                                }
                            }
                        }.metaselfRowSurface()
                        Section {
                            if page > 1 { Button("上一页") { Task { await load(page: page - 1) } }.disabled(loading) }
                            if result.nextCursor != nil { Button("下一页") { Task { await load(page: page + 1) } }.disabled(loading) }
                            Text("第 \(page) 页").foregroundStyle(.secondary)
                        }.metaselfRowSurface()
                    }
                }
            }.metaselfSurface()
            .task {
                let source = messageId?.components(separatedBy: "-part-").first ?? ""
                let index = Int(source.replacingOccurrences(of: "msg-", with: "")) ?? 1
                if let initialDay { start = initialDay; end = initialDay }
                await load(page: max(1, (index + 79) / 80))
                if !source.isEmpty { proxy.scrollTo(source, anchor: .top) }
            }
        }
        .navigationTitle("聊天原文")
    }

    private func load(page target: Int) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let filters = ["search": search, "sender": sender, "kind": kind, "start": start, "end": end, "page": String(target)].filter { !$0.value.isEmpty }
            result = try await session.authorized { try await $0.relationChat(personId, filters: filters, token: $1) }
            page = target
            problem = nil
        } catch APIError.server(status: 404, code: _, message: _, requestID: _) {
            problem = "这个人物还没有可用的聊天档案。"
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }
}

struct RelationMessageRow: View {
    let message: RelationChatMessage
    var body: some View {
        HStack {
          if message.isSelf { Spacer(minLength: 24) }
          VStack(alignment: .leading, spacing: 8) {
            Text("\(message.isSelf ? "我" : message.sender) · \(message.time)")
                .font(.footnote).foregroundStyle(.secondary)
            Text(message.text).textSelection(.enabled)
          }
          .padding(16)
          .background(message.isSelf ? MetaSelfStyle.selection : MetaSelfStyle.background,
                      in: RoundedRectangle(cornerRadius: 22, style: .continuous))
          if !message.isSelf { Spacer(minLength: 24) }
        }
        .padding(.vertical, 4)
        .listRowSeparator(.hidden)
    }
}

struct RelationAnalysisScreen: View {
    @Environment(AppSession.self) private var session
    let personId: String
    @State private var snapshot: RelationAnalysisSnapshot?
    @State private var editor: LedgerEditor?
    @State private var problem: String?
    @State private var running = false
    @State private var tab = "数量指标"
    @State private var selectedDay: String?
    private let tabs = ["指标台账", "数量指标", "时间指标"]

    var body: some View {
        List {
            HStack(spacing: 8) {
                ForEach(tabs, id: \.self) { option in
                    Button { tab = option } label: {
                        Text(option)
                            .font(.subheadline.weight(tab == option ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(tab == option ? Color.accentColor.opacity(0.15) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityAddTraits(tab == option ? .isSelected : [])
                }
            }
            if let archive = snapshot?.archive {
                Section {
                    Text(archive.analysisStatus == "ANALYZED" ? "已分析" : "待分析")
                    Button(archive.analysisStatus == "ANALYZED" ? "重新分析" : "计算分析") {
                        Task { await analyze() }
                    }.disabled(running || !archive.available)
                    if !archive.available { Text(archive.error ?? "聊天档案不可用").foregroundStyle(.secondary) }
                }.metaselfRowSurface()
            } else if snapshot != nil {
                Text("这个人物还没有连接聊天档案。").foregroundStyle(.secondary)
            }
            if let problem { Text(problem).foregroundStyle(.secondary) }
            if running { ProgressView("正在计算") }
            if tab == "指标台账", let ledger = snapshot?.ledger {
                Section("指标台账") {
                    Button("新增指标", systemImage: "plus") { editor = LedgerEditor() }
                    ForEach(ledger) { item in
                        Button { editor = LedgerEditor(savedId: item.id, name: item.name, calculation: item.calculation) } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.name).font(.headline)
                                Text(item.calculation).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.metaselfRowSurface()
            } else if let metrics = snapshot?.archive?.metrics {
                if tab == "数量指标" {
                    quantity(metrics)
                } else {
                    timing(metrics)
                }
            } else if tab != "指标台账" {
                Text("请先完成数据分析。").foregroundStyle(.secondary)
            }
        }.metaselfSurface()
        .navigationTitle("数据分析")
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load() }
        .sheet(item: $editor) { item in
            RelationLedgerEditor(personId: personId, record: item) { await load() }
        }
    }

    @ViewBuilder
    private func quantity(_ metrics: RelationMetricsSummary) -> some View {
        let mine = metrics.quantity.mine
        let other = metrics.quantity.other
        Section("双方数量对比") {
            comparison("每日动画表情平均数量", number(mine.animatedEmojiDailyAverage), number(other.animatedEmojiDailyAverage))
            comparison("每日动画表情最大数量", String(mine.animatedEmojiDailyMax), String(other.animatedEmojiDailyMax))
            comparison("每日图片平均数量", number(mine.imageDailyAverage), number(other.imageDailyAverage))
            comparison("每日图片最大数量", String(mine.imageDailyMax), String(other.imageDailyMax))
            comparison("每日聊天信息平均数量", number(mine.messageDailyAverage), number(other.messageDailyAverage))
            comparison("每日聊天信息最大数量", String(mine.messageDailyMax), String(other.messageDailyMax))
            if let totals = metrics.senderTotals {
                comparison("消息量", totals.mine.formatted(), totals.other.formatted())
                if let count = metrics.coverage?.nonSystemMessages, count > 0 {
                    comparison("消息量占比", percent(Double(totals.mine) / Double(count) * 100),
                               percent(Double(totals.other) / Double(count) * 100))
                }
            }
            comparison("先开口占比", percent(mine.initiationShare), percent(other.initiationShare))
            if let initiation = metrics.initiation {
                comparison("会话发起数量", initiation.mine.formatted(), initiation.other.formatted())
                comparison("会话发起占比", percent(initiation.selfRate), percent(initiation.otherRate))
            }
        }.metaselfRowSurface()
        Section("数量概览") {
            metric("消息总量", metrics.totalMessages.formatted())
            metric("活跃日", metrics.activeDays.formatted())
            if let sessions = metrics.sessions { metric("会话", sessions.count.formatted()) }
            if let coverage = metrics.coverage {
                metric("时间范围", "\(coverage.start ?? "—") 至 \(coverage.end ?? "—")")
            }
            if let initiation = metrics.initiation { metric("双向会话", initiation.bidirectional.formatted()) }
            if let rounds = metrics.rounds { metric("表达轮次", rounds.total.formatted()) }
            if let totals = metrics.senderTotals {
                let lower = min(totals.mine, totals.other)
                let upper = max(totals.mine, totals.other)
                metric("双方平衡", percent(upper == 0 ? 0 : Double(lower) / Double(upper) * 100))
            }
            metric("覆盖自然日", "\(metrics.quantity.coveredDays) 天")
            if let content = metrics.content {
                metric("文字消息", content.textMessages.formatted())
                metric("文字字符", content.textChars.formatted())
                metric("媒体消息占比", percent(content.mediaRate * 100))
            }
            if let longest = metrics.silence?.longestMinutes, longest > 0 {
                metric("最长沉默", minutes(longest))
            }
        }.metaselfRowSurface()
        if let trend = metrics.dailyTrend, !trend.isEmpty {
            Section("每日活跃轨迹") {
                Chart(trend, id: \.day) { point in
                    BarMark(x: .value("日期", point.day), y: .value("消息", point.total))
                    if selectedDay == point.day {
                        RuleMark(x: .value("选中日期", point.day)).foregroundStyle(.secondary)
                    }
                }
                .chartXSelection(value: $selectedDay)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .frame(height: 170)
                if let selectedDay, let point = trend.first(where: { $0.day == selectedDay }) {
                    NavigationLink("\(point.day) · \(point.total) 条 · 查看原文") {
                        RelationChatScreen(personId: personId, initialDay: point.day)
                    }
                }
            }.metaselfRowSurface()
        }
        if let trend = metrics.weeklyTrend, !trend.isEmpty {
            Section("每周对话密度") {
                Chart(trend, id: \.label) { point in
                    LineMark(x: .value("周", point.label), y: .value("消息", point.mine))
                        .foregroundStyle(by: .value("发送方", "我"))
                    LineMark(x: .value("周", point.label), y: .value("消息", point.other))
                        .foregroundStyle(by: .value("发送方", "对方"))
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .frame(height: 170)
            }.metaselfRowSurface()
        }
        if let trend = metrics.temperatureTrend, !trend.isEmpty {
            Section("关系温度基线") {
                Chart(trend, id: \.label) { point in
                    BarMark(x: .value("周", point.label), y: .value("互动活跃度", point.score))
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .frame(height: 170)
            }.metaselfRowSurface()
        }
        if let counts = metrics.typeCounts {
            let entries = counts.filter { $0.value > 0 }.sorted { $0.key < $1.key }
            if !entries.isEmpty {
                Section("消息类型") {
                    Chart(entries, id: \.key) { entry in
                        BarMark(x: .value("消息", entry.value),
                                y: .value("类型", Self.messageTypes[entry.key] ?? entry.key))
                    }
                    .frame(height: CGFloat(max(4, entries.count)) * 28)
                }.metaselfRowSurface()
            }
        }
    }

    @ViewBuilder
    private func timing(_ metrics: RelationMetricsSummary) -> some View {
        Section("双方时间对比") {
            comparison("最长沉默小时数", number(metrics.time.mine.longestSilenceHours),
                       number(metrics.time.other.longestSilenceHours))
            comparison("回复速度平均值", minutes(metrics.time.mine.replySpeedAverageMinutes),
                       minutes(metrics.time.other.replySpeedAverageMinutes))
            if let response = metrics.response {
                comparison("回复速度中位数", minutes(response.selfToOtherMedianMinutes), minutes(response.otherToSelfMedianMinutes))
                comparison("回复速度 P90", minutes(response.selfToOtherP90Minutes), minutes(response.otherToSelfP90Minutes))
                comparison("回复样本数", response.selfToOtherSampleCount.formatted(), response.otherToSelfSampleCount.formatted())
            }
            if let rounds = metrics.rounds {
                metric("总轮次（合计）", rounds.total.formatted())
                comparison("轮次数量", rounds.mine.formatted(), rounds.other.formatted())
                metric("每轮消息中位", number(rounds.medianMessages))
                metric("每轮文字中位", number(rounds.medianTextChars))
            }
            LabeledContent("免计入时段", value: metrics.time.quietHours)
        }.metaselfRowSurface()
        if let silence = metrics.silence {
            let segments = silence.segments.filter { $0.minutes <= 1_800 }.prefix(8)
            Section("沉默区间") {
                if segments.isEmpty { Text("没有 30 小时以内的沉默区间。").foregroundStyle(.secondary) }
                ForEach(Array(segments.enumerated()), id: \.offset) { _, item in
                    DisclosureGroup {
                        evidence(item.evidenceIds)
                    } label: {
                        interval(minutes(item.minutes), start: item.start, end: item.end)
                    }
                }
            }.metaselfRowSurface()
        }
        if let sessions = metrics.sessions, !sessions.isEmpty {
            Section("密集区间") {
                ForEach(Array(sessions.sorted { $0.messageCount > $1.messageCount }.prefix(8))) { item in
                    DisclosureGroup {
                        evidence(item.evidenceIds)
                    } label: {
                        let author = item.initiator == "self" ? "我" : item.initiator == "other" ? "对方" : "未知"
                        interval("\(author)发起 · \(item.messageCount) 条 · \(item.roundCount) 轮", start: item.start, end: item.end)
                    }
                }
            }.metaselfRowSurface()
        }
        NavigationLink("进入 AI 分析") { RelationReportScreen(personId: personId) }
        if let activity = metrics.weekdayHourlyActivity, !activity.isEmpty {
            Section("星期 × 小时") { heatmap(activity) }.metaselfRowSurface()
        }
        if let hours = metrics.hourlyActivity, !hours.isEmpty {
            Section("24 小时分布") {
                Chart(hours, id: \.hour) { hour in
                    BarMark(x: .value("时段", hour.hour), y: .value("消息", hour.total))
                }
                .chartXAxis { AxisMarks(values: .stride(by: 4)) }
                .frame(height: 170)
            }.metaselfRowSurface()
        }
    }

    private static let messageTypes = [
        "text": "文字", "image": "图片", "voice": "语音", "video": "视频", "emoji": "表情",
        "system": "系统", "location": "位置", "card": "名片", "voip": "通话", "other": "其他",
    ]

    private func heatmap(_ activity: [RelationMetricsSummary.Activity]) -> some View {
        let maximum = max(activity.map(\.total).max() ?? 0, 1)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 3) {
                    Text("星期").frame(width: 32)
                    ForEach(0..<24) { hour in
                        Text(hour.isMultiple(of: 3) ? String(hour) : "").frame(width: 18)
                    }
                }
                .font(.caption2)
                ForEach(1...7, id: \.self) { weekday in
                    HStack(spacing: 3) {
                        Text("周" + ["一", "二", "三", "四", "五", "六", "日"][weekday - 1]).frame(width: 32)
                        ForEach(activity.filter { $0.weekday == weekday }, id: \.hour) { point in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.accentColor.opacity(0.08 + 0.92 * Double(point.total) / Double(maximum)))
                                .frame(width: 18, height: 18)
                                .accessibilityLabel("\(point.hour) 点 · \(point.total) 条")
                        }
                    }
                    .font(.caption)
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        HStack {
            metricTitle(title)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private func comparison(_ title: String, _ mine: String, _ other: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            metricTitle(title)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { Text("我 · \(mine)"); Text("对方 · \(other)") }
                VStack(alignment: .leading) { Text("我 · \(mine)"); Text("对方 · \(other)") }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func metricTitle(_ title: String) -> some View {
        if let item = snapshot?.ledger.first(where: { $0.name == title }) {
            NavigationLink(title) {
                List {
                    Section("计算口径") { Text(item.calculation).textSelection(.enabled) }.metaselfRowSurface()
                }.metaselfSurface()
                .navigationTitle(item.name)
            }
        } else {
            Text(title)
        }
    }

    private func interval(_ title: String, start: String, end: String) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            Text("\(start) → \(end)").font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func evidence(_ ids: [String]) -> some View {
        if ids.isEmpty { Text("暂无原文证据").foregroundStyle(.secondary) }
        ForEach(Array(Set(ids.prefix(3))).sorted(), id: \.self) { id in
            NavigationLink("原文 " + id.replacingOccurrences(of: "msg-", with: "#")) {
                RelationChatScreen(personId: personId, messageId: id)
            }
        }
    }

    private func number(_ value: Double?) -> String {
        value?.formatted(.number.precision(.fractionLength(0...2))) ?? "—"
    }

    private func percent(_ value: Double?) -> String {
        value.map { number($0) + "%" } ?? "—"
    }

    private func minutes(_ value: Double?) -> String {
        guard let value else { return "—" }
        if value < 60 { return number(value) + " 分钟" }
        let remainder = value.truncatingRemainder(dividingBy: 60)
        let hours = Int(value / 60)
        return remainder == 0 ? "\(hours) 小时" : "\(hours) 小时 \(number(remainder)) 分"
    }

    private func load() async {
        do {
            snapshot = try await session.authorized { try await $0.relationAnalysis(personId, token: $1) }
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }

    private func analyze() async {
        running = true
        defer { running = false }
        do {
            try await session.authorized { try await $0.runRelationAnalysis(personId, token: $1) }
            await load()
        } catch { problem = appErrorMessage(error) }
    }
}

private struct LedgerEditor: Identifiable {
    let id = UUID()
    var savedId: String?
    var name = ""
    var calculation = ""
}

private struct RelationLedgerEditor: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let personId: String
    @State var record: LedgerEditor
    let saved: () async -> Void
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("指标名称", text: $record.name)
                TextField("计算口径", text: $record.calculation, axis: .vertical)
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }.metaselfSurface()
            .disabled(saving)
            .draftDismissProtection(dirty: dirty, busy: saving, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: record.name) { _, _ in dirty = true }
            .onChange(of: record.calculation) { _, _ in dirty = true }
            .navigationTitle(record.savedId == nil ? "新增指标" : "编辑指标")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(saving || record.name.isEmpty || record.calculation.isEmpty)
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            _ = try await session.authorized {
                try await $0.saveRelationLedger(personId, id: record.savedId, name: record.name, calculation: record.calculation, token: $1)
            }
            await saved()
            dismiss()
        } catch { problem = appErrorMessage(error) }
    }
}

struct RelationReportScreen: View {
    @Environment(AppSession.self) private var session
    let personId: String
    @State private var snapshot: RelationReportSnapshot?
    @State private var report: RelationAIReport?
    @State private var running = false
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                if snapshot?.configured == false {
                    Text("请先配置模型。").foregroundStyle(.secondary)
                    NavigationLink("模型设置") { FinanceModelSettingsScreen() }
                }
                if snapshot?.ready == false { Text("请先连接聊天档案并完成数据分析。").foregroundStyle(.secondary) }
                Button(report == nil ? "生成 AI 分析" : "重新生成") { Task { await generate() } }
                    .disabled(running || snapshot?.configured != true || snapshot?.ready != true)
                if running { ProgressView("正在生成分析") }
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }.metaselfRowSurface()
            if let topics = snapshot?.topics, !topics.isEmpty {
                Section("聊天主题") {
                    ForEach(topics, id: \.word) { topic in
                        DisclosureGroup {
                            if topic.evidenceIds.isEmpty { Text("暂无原文证据").foregroundStyle(.secondary) }
                            ForEach(Array(Set(topic.evidenceIds.prefix(3))).sorted(), id: \.self) { id in
                                NavigationLink("原文 " + id.replacingOccurrences(of: "msg-", with: "#")) {
                                    RelationChatScreen(personId: personId, messageId: id)
                                }
                            }
                        } label: {
                            LabeledContent(topic.word, value: "\(topic.count) 次")
                        }
                    }
                }.metaselfRowSurface()
            }
            if let report {
                Section("分析报告") {
                    LabeledContent("模型", value: report.model)
                    Text(report.createdAt, style: .date).foregroundStyle(.secondary)
                    Text((try? AttributedString(markdown: report.contentMarkdown,
                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(report.contentMarkdown))
                        .textSelection(.enabled)
                    if let evidence = report.evidenceJson {
                        LabeledContent("关联原文证据", value: "\(evidence.messageIds.count) 条")
                    }
                }.metaselfRowSurface()
            }
        }.metaselfSurface()
        .navigationTitle("AI 分析")
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            snapshot = try await session.authorized { try await $0.relationReport(personId, token: $1) }
            report = snapshot?.report
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }

    private func generate() async {
        running = true
        defer { running = false }
        do {
            report = try await session.authorized { try await $0.runRelationReport(personId, token: $1) }
            problem = nil
        } catch { problem = appErrorMessage(error) }
    }
}
