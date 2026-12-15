import MetaSelfCore
import PhotosUI
import SwiftUI

/// Unified Add & Edit drawer for a Wardrobe garment.
/// - Add mode (`garment == nil`): single-photo picker (`maxSelectionCount: 1`) + all garment attributes.
/// - Edit mode (`garment != nil`): existing photo preview + all garment attributes.
struct WardrobeItemEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session

    let garment: StudioGarment?
    let store: WardrobeStudioStore
    let onCreated: ((WardrobeItem) -> Void)?
    let onDeleted: ((String) -> Void)?

    @State private var pickedPhotoItem: PhotosPickerItem?
    @State private var pickedPhoto: WardrobePhoto?
    @State private var pickedPreviewImage: UIImage?
    @State private var loadingPhoto = false
    @State private var saving = false
    @State private var deleting = false
    @State private var confirmingDelete = false

    @State private var category: StudioCategory
    @State private var status: OwnershipStatus
    @State private var subcategory: String
    @State private var name: String
    @State private var selectedSeasons: Set<StudioSeason>
    @State private var sleeve: SleeveLength?
    @State private var thickness: GarmentThickness?
    @State private var wearSeasons: [TopLayer: Set<StudioSeason>]
    @State private var trouserLength: TrouserLength?
    @State private var pantColor: StandardPantColor?
    @State private var liftFit: LiftFitStatus?
    @State private var liftCmText: String

    @State private var primaryColorName: String
    @State private var primarySwatchHex: String
    @State private var showMultiColor: Bool
    @State private var colorComponents: [EditableColorPart]

    @State private var brand: String
    @State private var material: String
    @State private var fit: String
    @State private var length: String
    @State private var size: String
    @State private var comfort: String
    @State private var remarks: String
    @State private var validationError: String?

    struct EditableColorPart: Identifiable {
        let id = UUID()
        var name: String
        var hex: String
        var family: String
        var percent: Int
    }

    init(
        garment: StudioGarment?,
        defaultSeason: StudioSeason = .current,
        store: WardrobeStudioStore,
        onCreated: ((WardrobeItem) -> Void)? = nil,
        onDeleted: ((String) -> Void)? = nil
    ) {
        self.garment = garment
        self.store = store
        self.onCreated = onCreated
        self.onDeleted = onDeleted

        let a = garment?.attrs ?? WardrobeItemAttributes()
        _category = State(initialValue: garment?.category ?? .top)
        _status = State(initialValue: a.status)
        _subcategory = State(initialValue: garment?.subcategory ?? "")
        _name = State(initialValue: a.nameOverride ?? garment?.base.name ?? "")
        _selectedSeasons = State(initialValue: garment != nil ? Set(garment!.effectiveSeasons) : [defaultSeason])
        _sleeve = State(initialValue: a.sleeve)
        _thickness = State(initialValue: a.thickness)

        var wearMap: [TopLayer: Set<StudioSeason>] = [:]
        if let w = a.wear {
            for layer in TopLayer.allCases {
                let parsed = StudioSeason.parse(w[layer.rawValue])
                if !parsed.isEmpty { wearMap[layer] = Set(parsed) }
            }
        }
        _wearSeasons = State(initialValue: wearMap)
        _trouserLength = State(initialValue: a.trouserLength)
        _pantColor = State(initialValue: a.pantColor)
        _liftFit = State(initialValue: a.liftFit)
        _liftCmText = State(initialValue: a.liftCm.map { String(format: "%.1f", $0) } ?? "")

        _primaryColorName = State(initialValue: a.color ?? a.colors?.first?.name ?? "")
        _primarySwatchHex = State(initialValue: a.swatch ?? a.colors?.first?.hex ?? "")
        let hasMulti = (a.colors?.count ?? 0) > 1
        _showMultiColor = State(initialValue: hasMulti)
        let parts: [EditableColorPart] = (a.colors ?? []).map {
            EditableColorPart(name: $0.name, hex: $0.hex, family: $0.family, percent: Int(round($0.ratio * 100)))
        }
        _colorComponents = State(initialValue: parts.isEmpty ? [
            EditableColorPart(
                name: a.color ?? "白",
                hex: a.swatch ?? WardrobeColorHarmony.colorValue(a.color) ?? "#fdfcf8",
                family: WardrobeColorHarmony.knownFamily(a.color ?? "白") ?? "white",
                percent: 100
            )
        ] : parts)

        _brand = State(initialValue: a.brand ?? "")
        _material = State(initialValue: a.material ?? "")
        _fit = State(initialValue: a.fit ?? "")
        _length = State(initialValue: a.length ?? "")
        _size = State(initialValue: a.size ?? "")
        _comfort = State(initialValue: a.comfort ?? "")
        _remarks = State(initialValue: a.remarks ?? "")
    }

    private var isAdding: Bool { garment == nil }

    var body: some View {
        NavigationStack {
            Form {
                photoSection

                Section("基础信息") {
                    TextField("单品名称（可选）", text: $name)
                    Picker("所属大类", selection: $category) {
                        ForEach(StudioCategory.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("细分类别", selection: $subcategory) {
                        Text("未指定").tag("")
                        ForEach(category.subcategories, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("拥有状态", selection: $status) {
                        ForEach(OwnershipStatus.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }.metaselfRowSurface()

                Section("适用季节（可多选，清空将进入待补季节）") {
                    HStack(spacing: 10) {
                        ForEach(StudioSeason.allCases) { s in
                            let on = selectedSeasons.contains(s)
                            Button {
                                if on { selectedSeasons.remove(s) } else { selectedSeasons.insert(s) }
                            } label: {
                                Text(s.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .foregroundStyle(on ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                                    .background(on ? MetaSelfStyle.accent : MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }.metaselfRowSurface()

                if category == .top {
                    Section("上装分层属性") {
                        Picker("袖长", selection: $sleeve) {
                            Text("未指定").tag(SleeveLength?.none)
                            ForEach(SleeveLength.allCases) { Text($0.rawValue).tag(SleeveLength?.some($0)) }
                        }
                        Picker("厚薄", selection: $thickness) {
                            Text("未知").tag(GarmentThickness?.none)
                            ForEach(GarmentThickness.allCases) { Text($0.rawValue).tag(GarmentThickness?.some($0)) }
                        }
                        DisclosureGroup("按穿法分别设置季节（可选）") {
                            ForEach(TopLayer.allCases) { layer in
                                HStack {
                                    Text(layer.rawValue).font(.subheadline).frame(width: 44, alignment: .leading)
                                    ForEach(StudioSeason.allCases) { s in
                                        let active = wearSeasons[layer]?.contains(s) == true
                                        Button {
                                            var set = wearSeasons[layer] ?? []
                                            if active { set.remove(s) } else { set.insert(s) }
                                            wearSeasons[layer] = set.isEmpty ? nil : set
                                        } label: {
                                            Text(s.rawValue)
                                                .font(.caption.weight(.semibold))
                                                .frame(maxWidth: .infinity, minHeight: 30)
                                                .foregroundStyle(active ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                                                .background(active ? MetaSelfStyle.accent : MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 8))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }.metaselfRowSurface()
                } else if category == .bottom {
                    Section("裤装属性") {
                        Picker("裤长", selection: $trouserLength) {
                            Text("未指定").tag(TrouserLength?.none)
                            ForEach(TrouserLength.allCases) { Text($0.rawValue).tag(TrouserLength?.some($0)) }
                        }
                        Picker("裤装标准色（用于配色查表）", selection: $pantColor) {
                            Text("自动识别 / 不指定").tag(StandardPantColor?.none)
                            ForEach(StandardPantColor.allCases) { c in
                                Text(c.rawValue).tag(StandardPantColor?.some(c))
                            }
                        }
                    }.metaselfRowSurface()
                } else if category == .shoes {
                    Section("鞋履属性") {
                        Picker("增高垫适配", selection: $liftFit) {
                            Text("未测试").tag(LiftFitStatus?.none)
                            ForEach(LiftFitStatus.allCases) { Text($0.rawValue).tag(LiftFitStatus?.some($0)) }
                        }
                        TextField("实际增高 (cm)", text: $liftCmText)
                            .keyboardType(.decimalPad)
                    }.metaselfRowSurface()
                }

                Section("颜色与占比") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(WardrobeColorHarmony.namedColors, id: \.name) { item in
                                let selected = primaryColorName == item.name
                                Button {
                                    primaryColorName = item.name
                                    primarySwatchHex = item.hex
                                    if !showMultiColor {
                                        colorComponents = [
                                            EditableColorPart(
                                                name: item.name, hex: item.hex,
                                                family: WardrobeColorHarmony.knownFamily(item.name) ?? "gray",
                                                percent: 100
                                            )
                                        ]
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Circle()
                                            .fill(WardrobeColorHarmony.swiftUIColor(hex: item.hex))
                                            .frame(width: 26, height: 26)
                                            .overlay {
                                                Circle().strokeBorder(selected ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: selected ? 2.5 : 1)
                                            }
                                        Text(item.name).font(.caption2).foregroundStyle(selected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                                    }
                                    .frame(width: 38)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    TextField("主色名称（如 米白、藏青、橄榄绿）", text: $primaryColorName)
                    TextField("HEX 色值（如 #E5DAC4）", text: $primarySwatchHex)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Toggle("拼色 / 多色占比模式", isOn: $showMultiColor)

                    if showMultiColor {
                        let total = colorComponents.reduce(0) { $0 + $1.percent }
                        ForEach($colorComponents) { $part in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Circle()
                                        .fill(WardrobeColorHarmony.swiftUIColor(hex: part.hex))
                                        .frame(width: 18, height: 18)
                                        .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                                    TextField("颜色名", text: $part.name)
                                    TextField("#HEX", text: $part.hex)
                                        .font(.caption.monospaced())
                                        .frame(width: 84)
                                }
                                HStack {
                                    Picker("色系", selection: $part.family) {
                                        ForEach(WardrobeColorHarmony.familyDisplayNames, id: \.key) { f in
                                            Text(f.title).tag(f.key)
                                        }
                                    }
                                    .labelsHidden()
                                    Stepper("\(part.percent)%", value: $part.percent, in: 5...100, step: 5)
                                        .font(.caption.monospacedDigit())
                                }
                            }
                        }
                        .onDelete { colorComponents.remove(atOffsets: $0) }

                        HStack {
                            Button("添加辅助色", systemImage: "plus.circle") {
                                colorComponents.append(EditableColorPart(name: "棕", hex: "#815238", family: "brown", percent: 10))
                            }
                            Spacer()
                            Text("合计 \(total)%")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(total == 100 ? MetaSelfStyle.mint : MetaSelfStyle.hardwareRed)
                        }
                    }
                }.metaselfRowSurface()

                Section("品牌与穿着细节") {
                    TextField("品牌（如 COS、UNIQLO U）", text: $brand)
                    TextField("材质（如 羊毛、重磅棉）", text: $material)
                    TextField("版型（如 微宽松直筒、短夹克）", text: $fit)
                    TextField("长度 / 尺码", text: $size)
                    TextField("穿着感受", text: $comfort)
                    TextField("备注", text: $remarks, axis: .vertical)
                }.metaselfRowSurface()

                if let validationError {
                    Section {
                        Text(validationError).font(.footnote).foregroundStyle(MetaSelfStyle.hardwareRed)
                    }.metaselfRowSurface()
                }

                if garment != nil {
                    Section {
                        Button(role: .destructive) {
                            confirmingDelete = true
                        } label: {
                            HStack(spacing: 8) {
                                if deleting {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "trash")
                                }
                                Text(deleting ? "正在删除…" : "删除这件衣物")
                                    .font(.headline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundStyle(.white)
                            .background(MetaSelfStyle.hardwareRed, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .disabled(deleting || saving)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .metaselfSurface()
            .navigationTitle(isAdding ? "新增单品" : "编辑单品")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("确定删除这件衣物？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("确认删除", role: .destructive) { Task { await deleteGarment() } }
                Button("取消", role: .cancel) {}
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") {
                        Task { await save() }
                    }
                    .fontWeight(.semibold)
                    .disabled(saving || loadingPhoto || (isAdding && pickedPhoto == nil))
                }
            }
            .onChange(of: pickedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await loadPickedPhoto(newItem) }
            }
        }
    }

    // MARK: - Single Photo Section

    private var photoSection: some View {
        Section("照片（单张）") {
            if let garment {
                HStack(spacing: 14) {
                    WardrobeMiniThumb(item: garment.base)
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(garment.name).font(.subheadline.weight(.semibold))
                        Text("已保存原图").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                .padding(.vertical, 4)
            } else {
                HStack(spacing: 14) {
                    if let pickedPreviewImage {
                        Image(uiImage: pickedPreviewImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(MetaSelfStyle.background)
                            .frame(width: 84, height: 84)
                            .overlay {
                                if loadingPhoto {
                                    ProgressView()
                                } else {
                                    Image(systemName: "photo")
                                        .font(.title2)
                                        .foregroundStyle(MetaSelfStyle.muted)
                                }
                            }
                    }

                    PhotosPicker(selection: $pickedPhotoItem, matching: .images, photoLibrary: .shared()) {
                        Label(pickedPhoto == nil ? "从相册选择 1 张照片" : "更换照片", systemImage: "photo.on.rectangle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)
            }
        }.metaselfRowSurface()
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem) async {
        loadingPhoto = true
        validationError = nil
        defer { loadingPhoto = false }
        do {
            guard let raw = try await item.loadTransferable(type: Data.self),
                  let ui = UIImage(data: raw),
                  let jpeg = ui.jpegData(compressionQuality: 0.85) else {
                validationError = "无法读取这张照片，请重新选择。"
                return
            }
            pickedPhoto = WardrobePhoto(bytes: jpeg, format: .jpeg)
            pickedPreviewImage = ui
        } catch {
            validationError = "读取照片失败，请重试。"
        }
    }

    // MARK: - Unified Save

    private func save() async {
        validationError = nil
        guard let attrs = buildAttributes() else { return }

        if let garment {
            store.saveAttributes(attrs, for: garment.id)
            dismiss()
            return
        }

        guard let pickedPhoto else {
            validationError = "请先从相册选择 1 张衣物照片。"
            return
        }

        saving = true
        defer { saving = false }
        do {
            let baseCategory: WardrobeCategory = (category == .top && subcategory == "外套") ? .outerwear : category.toWardrobeCategory
            let baseSeason: WardrobeSeason = selectedSeasons.first?.toWardrobeSeason ?? .transitional
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let saved = try await session.authorized { api, _ in
                try await api.addWardrobeItems(
                    category: baseCategory,
                    season: baseSeason,
                    name: trimmedName.isEmpty ? nil : trimmedName,
                    photos: [pickedPhoto]
                )
            }
            if let created = saved.first {
                store.saveAttributes(attrs, for: created.id)
                onCreated?(created)
            }
            dismiss()
        } catch {
            validationError = appErrorMessage(error)
        }
    }

    private func deleteGarment() async {
        guard let garment else { return }
        deleting = true
        validationError = nil
        defer { deleting = false }
        do {
            try await session.authorized { api, token in
                try await api.deleteWardrobeItem(id: garment.id, accessToken: token)
            }
            onDeleted?(garment.id)
            dismiss()
        } catch {
            validationError = appErrorMessage(error)
        }
    }

    private func buildAttributes() -> WardrobeItemAttributes? {
        var next = garment?.attrs ?? WardrobeItemAttributes()
        next.categoryOverride = category
        next.status = status
        next.subcategory = subcategory.isEmpty ? nil : subcategory
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        next.nameOverride = trimmedName.isEmpty ? nil : trimmedName
        next.seasonText = StudioSeason.format(Array(selectedSeasons))

        if category == .top {
            next.sleeve = sleeve
            next.thickness = thickness
            var wearDict: [String: String] = [:]
            for (layer, set) in wearSeasons where !set.isEmpty {
                wearDict[layer.rawValue] = StudioSeason.format(Array(set))
            }
            next.wear = wearDict.isEmpty ? nil : wearDict
        } else if category == .bottom {
            next.trouserLength = trouserLength
            next.pantColor = pantColor
        } else if category == .shoes {
            next.liftFit = liftFit
            next.liftCm = Double(liftCmText.trimmingCharacters(in: .whitespaces))
        }

        if showMultiColor {
            let total = colorComponents.reduce(0) { $0 + $1.percent }
            guard total == 100 else {
                validationError = "拼色占比合计必须为 100%（当前 \(total)%）。"
                return nil
            }
            let sorted = colorComponents.sorted { $0.percent > $1.percent }
            let mapped = sorted.map {
                GarmentColorComponent(
                    name: $0.name.trimmingCharacters(in: .whitespaces),
                    hex: $0.hex.trimmingCharacters(in: .whitespaces),
                    family: $0.family,
                    ratio: Double($0.percent) / 100.0
                )
            }
            guard WardrobeColorHarmony.validPalette(mapped) else {
                validationError = "请检查每项颜色名称与 6 位 HEX 色值（如 #E5DAC4）。"
                return nil
            }
            next.colors = mapped
            next.color = mapped.first?.name
            next.swatch = mapped.first?.hex
            next.accent = mapped.count > 1 ? mapped[1].name : nil
        } else {
            let cName = primaryColorName.trimmingCharacters(in: .whitespacesAndNewlines)
            let cHex = primarySwatchHex.trimmingCharacters(in: .whitespacesAndNewlines)
            next.colors = nil
            next.accent = nil
            next.color = cName.isEmpty ? nil : cName
            next.swatch = cHex.isEmpty ? WardrobeColorHarmony.colorValue(cName) : cHex
        }

        next.brand = brand.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.material = material.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.fit = fit.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.length = length.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.size = size.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.comfort = comfort.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.remarks = remarks.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        return next
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
