import SwiftUI

struct PlayEditorField: Identifiable {
    enum Kind { case text, long, date, clock, number }

    let id: String
    let label: String
    var kind: Kind = .text
    var required = false

    init(_ id: String, _ label: String, _ kind: Kind = .text, required: Bool = false) {
        self.id = id
        self.label = label
        self.kind = kind
        self.required = required
    }
}

enum PlayPlaceEditor: String, Identifiable {
    case trip, district, flight, hotel, event
    var id: String { rawValue }

    var title: String {
        switch self {
        case .trip: "新增旅行"
        case .district: "新增地点"
        case .flight: "添加航班"
        case .hotel: "添加酒店"
        case .event: "添加当天记录"
        }
    }

    var fields: [PlayEditorField] {
        switch self {
        case .trip:
            [.init("title", "行程", required: true), .init("traveler", "旅客"), .init("note", "计价", .long)]
        case .district:
            [.init("district", "商圈", required: true), .init("project", "项目", required: true)]
        case .flight:
            [
                .init("date", "日期", .date, required: true),
                .init("origin", "出发地", required: true), .init("destination", "目的地", required: true),
                .init("flightNo", "航班号"), .init("cabin", "舱位"), .init("terminal", "航站楼"),
                .init("departTime", "起飞时间", .clock), .init("arriveTime", "到达时间", .clock),
                .init("fareYuan", "票面（元）", .number), .init("taxYuan", "税费（元）", .number),
                .init("totalYuan", "小计（元）", .number), .init("baggage", "行李", .long), .init("remark", "备注", .long)
            ]
        case .hotel:
            [
                .init("hotelName", "酒店名称", required: true),
                .init("checkIn", "入住日期", .date, required: true), .init("checkOut", "退房日期", .date),
                .init("nights", "晚数", .number), .init("paidYuan", "实付（元）", .number), .init("includes", "包含")
            ]
        case .event:
            [.init("date", "日期", .date, required: true), .init("body", "正文", .long, required: true)]
        }
    }
}

@MainActor
struct PlayEditorScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Connectivity.self) private var connectivity
    @State private var values: [String: String]
    @State private var dates: [String: Date]
    @State private var saving = false
    @State private var confirming = false
    @State private var errorMessage: String?
    private let title: String
    private let fields: [PlayEditorField]
    private let initialValues: [String: String]
    private let initialDates: [String: Date]
    private let serverSave: ([String: String]) async throws -> Void

    init(title: String, fields: [PlayEditorField], values: [String: String] = [:],
         serverSave: @escaping ([String: String]) async throws -> Void) {
        let now = Date()
        let dates = Dictionary(uniqueKeysWithValues: fields
            .filter { $0.required && ($0.kind == .date || $0.kind == .clock) }
            .map { ($0.id, now) })
        self.title = title
        self.fields = fields
        initialValues = values
        initialDates = dates
        self.serverSave = serverSave
        _values = State(initialValue: values)
        _dates = State(initialValue: dates)
    }

    private var changed: Bool { values != initialValues || dates != initialDates }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }.metaselfRowSurface()
                } else if !connectivity.isOnline {
                    Section { Label("联网后可保存", systemImage: "wifi.slash").foregroundStyle(.secondary) }.metaselfRowSurface()
                }
                Section {
                    ForEach(fields) { field in
                        input(field)
                    }
                }.metaselfRowSurface()
                .disabled(saving)
            }.metaselfSurface()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if changed { confirming = true } else { dismiss() }
                    }
                    .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") { Task { await save() } }
                        .disabled(saving || !connectivity.isOnline)
                }
            }
            .confirmationDialog("放弃未保存的修改？", isPresented: $confirming, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(changed || saving)
    }

    @ViewBuilder
    private func input(_ field: PlayEditorField) -> some View {
        let text = Binding(
            get: { values[field.id, default: ""] },
            set: { values[field.id] = $0 }
        )
        switch field.kind {
        case .text:
            VStack(alignment: .leading, spacing: 5) {
                Text(field.label + (field.required ? "（必填）" : "")).font(.subheadline)
                TextField(field.label, text: text).accessibilityLabel(field.label)
            }
        case .long:
            VStack(alignment: .leading) {
                Text(field.label).font(.subheadline)
                TextEditor(text: text)
                    .frame(minHeight: 100)
                    .accessibilityLabel(field.label)
            }
        case .number:
            VStack(alignment: .leading, spacing: 5) {
                Text(field.label).font(.subheadline)
                TextField("0", text: text).keyboardType(.decimalPad).accessibilityLabel(field.label)
            }
        case .date, .clock:
            if !field.required {
                Toggle("填写" + field.label, isOn: Binding(
                    get: { dates[field.id] != nil },
                    set: { dates[field.id] = $0 ? .now : nil }
                ))
            }
            if field.required || dates[field.id] != nil {
                let value = Binding(
                    get: { dates[field.id] ?? .now },
                    set: { dates[field.id] = $0 }
                )
                DatePicker(field.label, selection: value, displayedComponents: field.kind == .date ? .date : .hourAndMinute)
            }
        }
    }

    private func save() async {
        guard !saving else { return }
        var data = values
        for field in fields {
            if let date = dates[field.id] {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = field.kind == .clock ? "HH:mm" : "yyyy-MM-dd"
                data[field.id] = formatter.string(from: date)
            } else if field.kind == .number, let separator = Locale.current.decimalSeparator, separator != "." {
                data[field.id] = data[field.id]?.replacingOccurrences(of: separator, with: ".")
            }
        }
        data = data.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.value.isEmpty }
        if let missing = fields.first(where: { $0.required && data[$0.id] == nil }) {
            errorMessage = "请填写" + missing.label
            return
        }
        if let title = data["title"], title.utf16.count > (data["content"] == nil ? 191 : 160) {
            errorMessage = "标题过长，请缩短后再保存。"
            return
        }
        saving = true
        errorMessage = nil
        defer { saving = false }
        do {
            try await serverSave(data)
            dismiss()
        } catch {
            errorMessage = appErrorMessage(error)
        }
    }
}
