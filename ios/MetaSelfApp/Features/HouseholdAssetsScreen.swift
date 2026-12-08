import MetaSelfCore
import SwiftUI

@MainActor
struct HouseholdAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.colorScheme) private var colorScheme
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
            LazyVStack(alignment: .leading, spacing: 14) {
                if let assets {
                    overview(assets)
                    if !session.isNetworkAvailable {
                        TactileStatusBanner(offlineText: "离线 · 修改会在联网后同步")
                    }
                }
                if let error {
                    TactileStatusBanner(
                        errorText: error,
                        canRetry: true,
                        onRetry: { Task { await load() } }
                    )
                }
                if let assets, !assets.isEmpty {
                    if assets.count > pageSize || !query.isEmpty { search }
                    distribution
                } else if assets == nil && error == nil {
                    ProgressView("正在载入家庭资产").frame(maxWidth: .infinity, minHeight: 170)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle("家庭资产")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if assets?.isEmpty != true {
                    Button("添加资产", systemImage: "plus") { draft = AssetEditorSelection(asset: nil) }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("household-asset-add")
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
        return TactileCard(
            radius: HomeStyle.canvasRadius,
            padding: 20,
            spacing: 12,
            ambientGlow: MetaSelfStyle.violet,
            glowRadius: 165,
            isElevated: true,
            showDotGrid: true
        ) {
            TactileSectionHeader(title: "总估值", symbol: "square.grid.2x2", tint: MetaSelfStyle.violet) {
                Text("\(values.count) 件物品")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .monospacedDigit()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .tactileRecessed(radius: 10)
            }

            Text(yuan(total))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(MetaSelfStyle.ink)
                .monospacedDigit()
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .accessibilityIdentifier("household-asset-total")

            if values.isEmpty {
                Button {
                    draft = AssetEditorSelection(asset: nil)
                } label: {
                    Label("添加资产", systemImage: "plus")
                        .font(.headline.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 23, isElevated: true)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("household-asset-add")
            }
        }
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityHidden(true)
            TextField(
                "搜索物品", text: $query,
                prompt: Text("搜索物品").foregroundStyle(MetaSelfStyle.secondary)
            )
            .foregroundStyle(MetaSelfStyle.ink)
            .accessibilityIdentifier("household-asset-search")
            if !query.isEmpty {
                Button("清空搜索", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .tactileRecessed(radius: 16)
    }

    @ViewBuilder
    private var distribution: some View {
        if matching.isEmpty {
            ContentUnavailableView("没有匹配的物品", systemImage: "magnifyingglass")
        } else {
            Text("价值分布")
                .font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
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
                        let rect = frames[index].insetBy(dx: 3.5, dy: 3.5)
                        tile(asset, index: index, rect: rect)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }
                }
            }
        }
        .frame(height: pageAssets.count == 1 ? 162 : pageAssets.count <= 3 ? 286 : 352)
    }

    private func tile(_ asset: HouseholdAsset, index: Int, rect: CGRect) -> some View {
        let accent = AssetTileAccent.forIndex(index)
        let compact = rect.width < 104 || rect.height < 82
        let tileRadius: CGFloat = compact ? 14 : 18
        let isTop = index == 0

        return Button {
            draft = AssetEditorSelection(asset: asset)
        } label: {
            ZStack(alignment: .topLeading) {
                if isTop && !compact {
                    HomeDotGridBackdrop(
                        spacing: 7,
                        dotSize: 1.3,
                        color: accent.opacity(colorScheme == .dark ? 0.24 : 0.16)
                    )
                    .mask {
                        LinearGradient(
                            colors: [.black.opacity(0.85), .clear],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    }
                }

                VStack(alignment: .leading, spacing: compact ? 3 : 6) {
                    HStack(alignment: .top) {
                        Circle()
                            .fill(accent)
                            .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
                            .shadow(color: colorScheme == .dark ? accent.opacity(0.8) : .clear, radius: 4)
                        Spacer(minLength: 0)
                    }
                    .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    Text(asset.name)
                        .font(compact ? .footnote.weight(.semibold) : .headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .lineLimit(compact ? 1 : 2)
                        .minimumScaleFactor(0.78)
                    Text(yuan(Decimal(asset.valueFen)))
                        .font(compact ? .caption.weight(.medium) : .subheadline.weight(.semibold))
                        .foregroundStyle(isTop ? accent : MetaSelfStyle.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.66)
                }
                .padding(compact ? 9 : 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .tactileSurface(
                isTop ? MetaSelfStyle.featuredSurface : MetaSelfStyle.surface,
                radius: tileRadius,
                ambientGlow: accent,
                glowCenter: .topLeading,
                glowRadius: compact ? 75 : 135,
                isElevated: isTop
            )
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel(asset.name)
        .accessibilityValue(yuan(Decimal(asset.valueFen)))
        .accessibilityIdentifier("household-asset-tile-" + asset.id)
    }

    private var accessibleMap: some View {
        let top = Double(max(1, pageAssets.first?.valueFen ?? 0))
        return ForEach(Array(pageAssets.enumerated()), id: \.element.id) { index, asset in
            let accent = AssetTileAccent.forIndex(index)
            Button { draft = AssetEditorSelection(asset: asset) } label: {
                TactileCard(radius: 18, padding: 16, spacing: 10, ambientGlow: accent, glowRadius: 100) {
                    Text(asset.name)
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                    Text(yuan(Decimal(asset.valueFen)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .monospacedDigit()
                    TactileProgressTrack(fraction: Double(asset.valueFen) / top, tint: accent, height: 6)
                }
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
                .labelStyle(.iconOnly)
                .foregroundStyle(page == 0 ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                .frame(width: 44, height: 44)
                .disabled(page == 0)
            Spacer()
            Text("\(page * pageSize + 1)–\(min((page + 1) * pageSize, matching.count)) / \(matching.count)")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(MetaSelfStyle.secondary)
            Spacer()
            Button("下一组", systemImage: "chevron.right") { page += 1 }
                .labelStyle(.iconOnly)
                .foregroundStyle(page + 1 == pageCount ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                .frame(width: 44, height: 44)
                .disabled(page + 1 == pageCount)
        }
        .padding(.horizontal, 6)
        .tactileRecessed(radius: 22)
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

private enum AssetTileAccent {
    static func forIndex(_ index: Int) -> Color {
        let accents: [Color] = [
            MetaSelfStyle.violet,
            MetaSelfStyle.dataPink,
            MetaSelfStyle.info,
            MetaSelfStyle.mint,
            MetaSelfStyle.amber,
            MetaSelfStyle.coral
        ]
        return accents[index % accents.count]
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
                        Text("¥").foregroundStyle(MetaSelfStyle.violet).accessibilityHidden(true)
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
