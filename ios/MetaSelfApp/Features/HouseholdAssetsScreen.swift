import MetaSelfCore
import SwiftUI

@MainActor
struct HouseholdAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var assets: [HouseholdAsset]?
    @State private var draft: AssetEditorSelection?
    @State private var query = ""
    @State private var page = 0
    @State private var error: String?
    @State private var revision = 0

    private let pageSize = 6
    private var matching: [HouseholdAsset] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let values = assets ?? []
        return (term.isEmpty ? values : values.filter { $0.name.localizedStandardContains(term) })
            .sorted { $0.valueFen == $1.valueFen ? $0.id < $1.id : $0.valueFen > $1.valueFen }
    }
    private var pageCount: Int { max(1, (matching.count + pageSize - 1) / pageSize) }
    private var pageAssets: [HouseholdAsset] { Array(matching.dropFirst(page * pageSize).prefix(pageSize)) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if let assets {
                    overview(assets)
                    if !session.isNetworkAvailable {
                        Label("离线 · 修改会在联网后同步", systemImage: "wifi.slash")
                            .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).foregroundStyle(MetaSelfStyle.secondary)
                        Button("重试") { Task { await load() } }.frame(minHeight: 44)
                    }.font(.subheadline)
                }
                if let assets, !assets.isEmpty {
                    if assets.count > pageSize || !query.isEmpty { search }
                    distribution
                } else if assets == nil && error == nil {
                    ProgressView("正在载入家庭资产").frame(maxWidth: .infinity, minHeight: 170)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle("家庭资产")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if assets?.isEmpty != true {
                    Button("添加资产", systemImage: "plus") { draft = AssetEditorSelection(asset: nil) }
                        .labelStyle(.iconOnly).accessibilityIdentifier("household-asset-add")
                }
            }
        }
        .sheet(item: $draft) { selected in
            HouseholdAssetEditor(asset: selected.asset, onSave: save)
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await session.synchronize(); await load() }
        .onChange(of: pageCount) { _, count in page = min(page, count - 1) }
        .onChange(of: query) { _, _ in page = 0 }
    }

    private func overview(_ values: [HouseholdAsset]) -> some View {
        let total = values.reduce(Decimal.zero) { $0 + Decimal($1.valueFen) }
        return VStack(alignment: .leading, spacing: 11) {
            Label("总估值", systemImage: "square.grid.2x2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.accent)
            Text(yuan(total))
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .accessibilityIdentifier("household-asset-total")
            Text("\(values.count) 件物品")
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
            if values.isEmpty {
                Button("添加资产", systemImage: "plus") { draft = AssetEditorSelection(asset: nil) }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("household-asset-add")
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [MetaSelfStyle.featuredSurface, MetaSelfStyle.highlight],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 24)
        )
    }

    private var search: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").foregroundStyle(MetaSelfStyle.secondary).accessibilityHidden(true)
            TextField("搜索物品", text: $query)
                .accessibilityIdentifier("household-asset-search")
            if !query.isEmpty {
                Button("清空搜索", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(MetaSelfStyle.surface, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var distribution: some View {
        if matching.isEmpty {
            ContentUnavailableView("没有匹配的物品", systemImage: "magnifyingglass")
        } else {
            Text("价值分布").font(.headline).accessibilityAddTraits(.isHeader)
            if dynamicType.isAccessibilitySize {
                accessibleMap
            } else {
                mosaic
            }
            if pageCount > 1 { pagination }
        }
    }

    private var mosaic: some View {
        GeometryReader { geometry in
            let frames = HouseholdAssetMap.frames(values: pageAssets.map(\.valueFen),
                                                   in: CGRect(origin: .zero, size: geometry.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(pageAssets.enumerated()), id: \.element.id) { index, asset in
                    if frames.indices.contains(index) {
                        let rect = frames[index].insetBy(dx: 3, dy: 3)
                        tile(asset, index: index, rect: rect)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }
                }
            }
        }
        .frame(height: pageAssets.count == 1 ? 158 : pageAssets.count <= 3 ? 280 : 345)
    }

    private func tile(_ asset: HouseholdAsset, index: Int, rect: CGRect) -> some View {
        let palette = AssetTilePalette.forIndex(index)
        let compact = rect.width < 104 || rect.height < 82
        return Button {
            draft = AssetEditorSelection(asset: asset)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                Spacer(minLength: 0)
                Text(asset.name)
                    .font(compact ? .footnote.weight(.semibold) : .headline)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.78)
                Text(yuan(Decimal(asset.valueFen)))
                    .font(compact ? .caption.weight(.medium) : .subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.66)
            }
            .foregroundStyle(palette.ink)
            .padding(compact ? 8 : 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .background(palette.surface, in: .rect(cornerRadius: compact ? 12 : 17))
            .contentShape(.rect)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel(asset.name)
        .accessibilityValue(yuan(Decimal(asset.valueFen)))
        .accessibilityIdentifier("household-asset-tile-" + asset.id)
    }

    private var accessibleMap: some View {
        let top = Double(max(1, pageAssets.first?.valueFen ?? 0))
        return ForEach(pageAssets) { asset in
            Button { draft = AssetEditorSelection(asset: asset) } label: {
                VStack(alignment: .leading, spacing: 9) {
                    Text(asset.name).font(.headline)
                    Text(yuan(Decimal(asset.valueFen))).monospacedDigit()
                    ProgressView(value: Double(asset.valueFen), total: top)
                        .tint(MetaSelfStyle.accent).accessibilityHidden(true)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(MetaSelfStyle.surface, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .accessibilityLabel(asset.name)
            .accessibilityValue(yuan(Decimal(asset.valueFen)))
            .accessibilityIdentifier("household-asset-tile-" + asset.id)
        }
    }

    private var pagination: some View {
        HStack {
            Button("上一组", systemImage: "chevron.left") { page -= 1 }
                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).disabled(page == 0)
            Spacer()
            Text("\(page * pageSize + 1)–\(min((page + 1) * pageSize, matching.count)) / \(matching.count)")
                .font(.footnote.monospacedDigit()).foregroundStyle(MetaSelfStyle.secondary)
            Spacer()
            Button("下一组", systemImage: "chevron.right") { page += 1 }
                .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).disabled(page + 1 == pageCount)
        }
    }

    private func load() async {
        let started = revision
        error = nil
        do {
            let result = try await session.authorized { api, token in
                try await api.householdAssets(accessToken: token)
            }
            if !Task.isCancelled && revision == started { assets = result }
        } catch {
            if !Task.isCancelled && revision == started { self.error = appErrorMessage(error) }
        }
    }

    private func save(_ existing: HouseholdAsset?, _ name: String, _ valueFen: Int) async throws {
        let saved = try await session.authorized { api, token in
            try await api.saveHouseholdAsset(existing: existing, name: name, valueFen: valueFen, accessToken: token)
        }
        revision += 1
        assets = [saved] + (assets ?? []).filter { $0.id != saved.id }
        error = nil
        if existing == nil { query = ""; page = 0 }
    }
}

private struct AssetTilePalette {
    let surface: Color
    let ink: Color

    static func forIndex(_ index: Int) -> Self {
        let tones: [(UInt32, UInt32, UInt32, UInt32)] = [
            (0x405537, 0xBCCC9F, 0xFFFFFF, 0x202819),
            (0xDDE8D4, 0x394735, 0x273B28, 0xE6F0E1),
            (0xEEE2CB, 0x4B3E2D, 0x4D3824, 0xF6E9D4),
            (0xD9E5E9, 0x344752, 0x243D4B, 0xE1EFF5),
            (0xE8E0D9, 0x493F3C, 0x453935, 0xF3E9E4),
            (0xE8EBE0, 0x343C30, 0x2D382A, 0xE6EEE0),
        ]
        let (light, dark, lightInk, darkInk) = tones[index % tones.count]
        return Self(surface: MetaSelfStyle.adaptive(light, dark), ink: MetaSelfStyle.adaptive(lightInk, darkInk))
    }
}

private struct AssetEditorSelection: Identifiable {
    let id = UUID()
    let asset: HouseholdAsset?
}

@MainActor
private struct HouseholdAssetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var name: String
    @State private var value: String
    @State private var busy = false
    @State private var confirmingDiscard = false
    @State private var error: String?
    let asset: HouseholdAsset?
    let onSave: (HouseholdAsset?, String, Int) async throws -> Void

    init(asset: HouseholdAsset?, onSave: @escaping (HouseholdAsset?, String, Int) async throws -> Void) {
        self.asset = asset
        self.onSave = onSave
        _name = State(initialValue: asset?.name ?? "")
        _value = State(initialValue: asset.map { NSDecimalNumber(decimal: Decimal($0.valueFen) / 100).stringValue } ?? "")
    }

    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valueFen: Int? { HouseholdAsset.parseYuan(value, decimalSeparator: locale.decimalSeparator ?? ".") }
    private var valid: Bool { !title.isEmpty && title.utf16.count <= HouseholdAsset.nameLimit && valueFen != nil }
    private var dirty: Bool {
        if let asset { return name != asset.name || valueFen != asset.valueFen }
        return !name.isEmpty || !value.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("物品名称") {
                    TextField("例如 笔记本电脑", text: $name)
                        .accessibilityLabel("物品名称").accessibilityIdentifier("household-asset-name")
                }.metaselfRowSurface()
                Section("人民币估值") {
                    HStack {
                        Text("¥").foregroundStyle(MetaSelfStyle.accent).accessibilityHidden(true)
                        TextField("0.00", text: $value)
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("人民币估值").accessibilityIdentifier("household-asset-value")
                    }
                }.metaselfRowSurface()
                if title.utf16.count > HouseholdAsset.nameLimit {
                    Text("物品名称最多 120 字符。").foregroundStyle(MetaSelfStyle.secondary)
                }
                if !value.isEmpty && valueFen == nil {
                    Text("请输入有效金额，最多两位小数。").foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error { Text(error).foregroundStyle(MetaSelfStyle.secondary) }
            }
            .metaselfSurface()
            .navigationTitle(asset == nil ? "添加资产" : "编辑资产")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(busy)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if dirty { confirmingDiscard = true } else { dismiss() } }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await submit() } }.disabled(busy || !valid)
                }
            }
            .draftDismissProtection(dirty: dirty, busy: busy, confirming: $confirmingDiscard) { dismiss() }
        }
    }

    private func submit() async {
        guard !busy, valid, let valueFen else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await onSave(asset, title, valueFen)
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}

private func yuan(_ fen: Decimal) -> String {
    (fen / 100).formatted(.currency(code: "CNY").locale(Locale(identifier: "zh_CN"))
        .precision(.fractionLength(0...2)))
}
