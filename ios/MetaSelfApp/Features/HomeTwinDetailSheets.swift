import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shared Reusable Micro-Components

struct DataStateBadge: View {
    let state: DataVerificationState

    var body: some View {
        Text(state.label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(state.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(state.tint.opacity(0.14), in: Capsule())
    }
}

struct DetailAttributeRow: View {
    let label: String
    let value: String
    var state: DataVerificationState? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
                .frame(minWidth: 76, alignment: .leading)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Text(value.isEmpty ? "待补充" : value)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(value.isEmpty || value.contains("待") ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
                    .multilineTextAlignment(.trailing)
                if let state {
                    DataStateBadge(state: state)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 1. Room Detail & Editor Sheet (7 Unified Modules)

struct HomeRoomDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    let roomID: String
    let onOpenAsset: (String) -> Void
    let onOpenDesign: (String) -> Void
    let onOpenDocument: (String) -> Void
    let onAddAssetForRoom: (String) -> Void

    @State private var editing = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var room: HomeRoom? { store.room(id: roomID) }

    var body: some View {
        NavigationStack {
            Group {
                if let room {
                    ScrollView {
                        VStack(alignment: .leading, spacing: HomeStyle.gap) {
                            headerCard(room)
                            basicInfoCard(room)
                            structureAndLayoutCard(room)
                            mediaGalleryCard(room)
                            finishesCard(room)
                            roomAssetsCard(room)
                            designExperienceCard(room)
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 32)
                    }
                    .scrollIndicators(.hidden)
                    .metaselfSurface()
                    .navigationTitle(room.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("编辑") { editing = true }
                                .accessibilityIdentifier("room-detail-edit")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { dismiss() }
                        }
                    }
                    .sheet(isPresented: $editing) {
                        HomeRoomEditorSheet(room: room) { updated in
                            store.updateRoom(updated)
                        }
                    }
                    .onChange(of: pickedPhoto) { _, item in
                        guard let item else { return }
                        Task {
                            if let data = try? await item.loadTransferable(type: Data.self) {
                                store.addPhoto(toRoom: room.id, data: data)
                            }
                            pickedPhoto = nil
                        }
                    }
                } else {
                    ContentUnavailableView("找不到该房间档案", systemImage: "square.dashed")
                }
            }
        }
    }

    private func headerCard(_ room: HomeRoom) -> some View {
        TactileCard(padding: 18, spacing: 8, ambientGlow: room.zone.tint, isElevated: true) {
            HStack(spacing: 12) {
                HomeGlowIcon(symbol: room.symbol, tint: room.zone.tint, size: 22)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(room.name)
                            .font(.title3.weight(.semibold))
                        DataStateBadge(state: room.areaState)
                    }
                    Text("\(room.zone.title) · \(room.areaText)")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                Spacer()
            }
            Text(room.purpose)
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.ink)
        }
    }

    private func basicInfoCard(_ room: HomeRoom) -> some View {
        TactileCard(padding: 16, spacing: 6) {
            TactileSectionHeader(title: "基础属性", symbol: "ruler", tint: MetaSelfStyle.coral) { EmptyView() }
            DetailAttributeRow(label: "空间用途", value: room.purpose)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "面积", value: room.areaText, state: room.areaState)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "长 × 宽", value: room.dimensionsText)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "层高", value: room.ceilingHeightText)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "装修风格", value: room.styleName)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "主色调", value: room.primaryColors)
        }
    }

    private func structureAndLayoutCard(_ room: HomeRoom) -> some View {
        TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "空间结构与布局", symbol: "rectangle.split.3x3", tint: MetaSelfStyle.amber) { EmptyView() }
            VStack(alignment: .leading, spacing: 4) {
                Text("空间结构")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Text(room.structureSummary)
                    .font(.subheadline)
            }
            Divider().overlay(MetaSelfStyle.border)
            VStack(alignment: .leading, spacing: 4) {
                Text("空间布局")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Text(room.layoutNotes)
                    .font(.subheadline)
            }
        }
    }

    private func mediaGalleryCard(_ room: HomeRoom) -> some View {
        let photos = store.roomPhotoFilenames(for: room)
        let docs = store.documents(forRoom: room.id).filter { $0.kind != .photo }
        return TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "真实影像", symbol: "photo.on.rectangle", tint: MetaSelfStyle.info) {
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    Label("导入照片", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .tactileRecessed(radius: 10)
                }
            }

            if photos.isEmpty && docs.isEmpty {
                Text("尚未添加该房间的真实照片或视频。支持完全离线直接导入，留档以便与三维模型对照。")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            if !photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(photos, id: \.self) { file in
                            if let image = store.loadImage(named: file) {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 150, height: 112)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    Button {
                                        store.removePhoto(fromRoom: room.id, filename: file)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.white)
                                            .background(Color.black.opacity(0.45), in: Circle())
                                    }
                                    .padding(6)
                                }
                            }
                        }
                    }
                }
            }

            ForEach(docs) { doc in
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onOpenDocument(doc.id)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: doc.kind.symbol)
                            .foregroundStyle(MetaSelfStyle.info)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doc.title).font(.subheadline.weight(.medium))
                            Text(doc.subtitle).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Spacer()
                        TactileChevronBadge()
                    }
                    .padding(10)
                    .tactileRecessed(radius: 12)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func finishesCard(_ room: HomeRoom) -> some View {
        TactileCard(padding: 16, spacing: 6) {
            TactileSectionHeader(title: "装修属性", symbol: "paintpalette", tint: MetaSelfStyle.violet) { EmptyView() }
            DetailAttributeRow(label: "墙面", value: room.finishes.wall)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "地面", value: room.finishes.floor)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "吊顶", value: room.finishes.ceiling)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "灯光", value: room.finishes.lighting)
            Divider().overlay(MetaSelfStyle.border)
            DetailAttributeRow(label: "配色", value: room.finishes.colorScheme)
        }
    }

    private func roomAssetsCard(_ room: HomeRoom) -> some View {
        let items = store.assets(in: room.id)
        return TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "空间内资产", symbol: "sofa", tint: MetaSelfStyle.amber) {
                Button {
                    let id = room.id
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        onAddAssetForRoom(id)
                    }
                } label: {
                    Label("新增", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .tactileRecessed(radius: 10)
                }
                .buttonStyle(.plain)
            }

            if items.isEmpty {
                Text("暂未记录该房间的家具、家电或设施。")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                ForEach(items) { asset in
                    Button {
                        let id = asset.id
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            onOpenAsset(id)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            HomeGlowIcon(symbol: asset.category.symbol, tint: asset.category.tint, size: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(asset.name).font(.subheadline.weight(.medium))
                                Text("\(asset.category.title) · \(asset.dimensions)")
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            TactileChevronBadge()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .tactileRecessed(radius: 12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("room-asset-\(asset.id)")
                }
            }
        }
    }

    private func designExperienceCard(_ room: HomeRoom) -> some View {
        let designs = store.designs(forRoom: room.id)
        return TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "空间设计经验", symbol: "sparkles", tint: MetaSelfStyle.violet) { EmptyView() }
            VStack(alignment: .leading, spacing: 4) {
                Text("满意的设计")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.mint)
                Text(room.designExperience.isEmpty ? "待补充" : room.designExperience)
                    .font(.subheadline)
            }
            Divider().overlay(MetaSelfStyle.border)
            VStack(alignment: .leading, spacing: 4) {
                Text("不合理之处与改进方向")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.amber)
                Text(room.improvementNotes.isEmpty ? "待补充" : room.improvementNotes)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            if !designs.isEmpty {
                Divider().overlay(MetaSelfStyle.border)
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联设计语言")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                    FlowTagStack(items: designs.map(\.title)) { title in
                        if let match = designs.first(where: { $0.title == title }) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onOpenDesign(match.id)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct HomeRoomEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HomeRoom
    let onSave: (HomeRoom) -> Void

    init(room: HomeRoom, onSave: @escaping (HomeRoom) -> Void) {
        _draft = State(initialValue: room)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础属性") {
                    TextField("房间名称", text: $draft.name)
                    Picker("空间分区", selection: $draft.zone) {
                        ForEach(RoomZone.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("空间用途", text: $draft.purpose)
                    TextField("面积（如 18.5 m²）", text: $draft.areaText)
                    Picker("面积数据状态", selection: $draft.areaState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                    TextField("长 × 宽（如 4.8 × 3.8 m）", text: $draft.dimensionsText)
                    TextField("层高（如 2.75 m）", text: $draft.ceilingHeightText)
                }
                Section("结构与布局") {
                    TextField("空间结构", text: $draft.structureSummary, axis: .vertical).lineLimit(2...5)
                    TextField("空间布局", text: $draft.layoutNotes, axis: .vertical).lineLimit(2...5)
                }
                Section("装修属性") {
                    TextField("风格", text: $draft.styleName)
                    TextField("主色调", text: $draft.primaryColors)
                    TextField("墙面", text: $draft.finishes.wall)
                    TextField("地面", text: $draft.finishes.floor)
                    TextField("吊顶", text: $draft.finishes.ceiling)
                    TextField("灯光", text: $draft.finishes.lighting)
                    TextField("配色", text: $draft.finishes.colorScheme)
                }
                Section("设计经验与改进") {
                    TextField("满意的设计", text: $draft.designExperience, axis: .vertical).lineLimit(2...6)
                    TextField("不合理之处与改进方向", text: $draft.improvementNotes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle("编辑\(draft.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - 2. Single Asset Detail & Editor Sheet

struct HomeAssetDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    let assetID: String
    let onOpenRoom: (String) -> Void
    let onOpenDesign: (String) -> Void
    let onOpenDocument: (String) -> Void

    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var asset: HomeAsset? { store.asset(id: assetID) }

    var body: some View {
        NavigationStack {
            Group {
                if let asset {
                    let room = store.room(id: asset.roomID)
                    let linkedDesigns = store.designs(forAsset: asset)
                    let linkedDocs = store.documents(forAsset: asset.id)

                    ScrollView {
                        VStack(alignment: .leading, spacing: HomeStyle.gap) {
                            // Summary Header
                            TactileCard(padding: 18, spacing: 10, ambientGlow: asset.category.tint, isElevated: true) {
                                HStack(alignment: .top, spacing: 12) {
                                    HomeGlowIcon(symbol: asset.category.symbol, tint: asset.category.tint, size: 22)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(asset.name)
                                                .font(.title3.weight(.semibold))
                                            DataStateBadge(state: asset.dataState)
                                        }
                                        Text("\(asset.category.title) · \(room?.name ?? "未指定房间")")
                                            .font(.subheadline)
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                    }
                                    Spacer()
                                }

                                HStack(spacing: 8) {
                                    Label(asset.reuseVerdict.title, systemImage: "arrow.triangle.2.circlepath")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(asset.reuseVerdict.tint)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(asset.reuseVerdict.tint.opacity(0.14), in: Capsule())

                                    if let room {
                                        Button {
                                            dismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                                onOpenRoom(room.id)
                                            }
                                        } label: {
                                            Label("所在空间：\(room.name)", systemImage: "arrow.up.right")
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(MetaSelfStyle.ink)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .tactileRecessed(radius: 10)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            // Basic Attributes
                            TactileCard(padding: 16, spacing: 6) {
                                TactileSectionHeader(title: "资产属性", symbol: "list.bullet.rectangle", tint: asset.category.tint) { EmptyView() }
                                DetailAttributeRow(label: "品牌", value: asset.brand)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "型号", value: asset.model)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "长 × 宽 × 高", value: asset.dimensions)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "购买价格", value: asset.price)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "材质", value: asset.material)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "颜色", value: asset.color)
                                Divider().overlay(MetaSelfStyle.border)
                                DetailAttributeRow(label: "购买渠道", value: asset.purchaseChannel)
                            }

                            // Experience & Relocation Reuse
                            TactileCard(padding: 16, spacing: 10) {
                                TactileSectionHeader(title: "使用体验与未来复用", symbol: "arrow.triangle.branch", tint: MetaSelfStyle.mint) { EmptyView() }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("使用体验")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                    Text(asset.experience.isEmpty ? "记录实际使用感受、优缺点及是否值得再次购买。" : asset.experience)
                                        .font(.subheadline)
                                }
                                Divider().overlay(MetaSelfStyle.border)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("未来复用与换房适配")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                    Text(asset.relocationReuse.isEmpty ? "记录是否适合搬迁、是否值得保留及对新住宅空间要求。" : asset.relocationReuse)
                                        .font(.subheadline)
                                }
                            }

                            // Photos & Linked Designs / Documents
                            TactileCard(padding: 16, spacing: 10) {
                                TactileSectionHeader(title: "照片与跨层关联", symbol: "link", tint: MetaSelfStyle.violet) {
                                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                        Label("添加照片", systemImage: "photo.badge.plus")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .tactileRecessed(radius: 10)
                                    }
                                }

                                if !asset.photoFilenames.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 10) {
                                            ForEach(asset.photoFilenames, id: \.self) { file in
                                                if let img = store.loadImage(named: file) {
                                                    Image(uiImage: img)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 136, height: 100)
                                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                }
                                            }
                                        }
                                    }
                                }

                                if !linkedDesigns.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("关联设计经验")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                        FlowTagStack(items: linkedDesigns.map(\.title)) { title in
                                            if let d = linkedDesigns.first(where: { $0.title == title }) {
                                                dismiss()
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                                    onOpenDesign(d.id)
                                                }
                                            }
                                        }
                                    }
                                }

                                if !linkedDocs.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("关联档案与凭证")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                        ForEach(linkedDocs) { doc in
                                            Button {
                                                dismiss()
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                                    onOpenDocument(doc.id)
                                                }
                                            } label: {
                                                HStack {
                                                    Label(doc.title, systemImage: doc.kind.symbol)
                                                        .font(.footnote.weight(.medium))
                                                    Spacer()
                                                    TactileChevronBadge()
                                                }
                                                .padding(10)
                                                .tactileRecessed(radius: 12)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Text("删除此资产档案")
                                    .font(.footnote.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .tactileRecessed(radius: 14)
                            }
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 32)
                    }
                    .scrollIndicators(.hidden)
                    .metaselfSurface()
                    .navigationTitle("资产档案")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("编辑") { editing = true }
                                .accessibilityIdentifier("asset-detail-edit")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { dismiss() }
                        }
                    }
                    .sheet(isPresented: $editing) {
                        HomeAssetEditorSheet(store: store, existing: asset, defaultRoomID: asset.roomID) { updated in
                            store.saveAsset(updated)
                        }
                    }
                    .confirmationDialog("删除「\(asset.name)」？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("确认删除", role: .destructive) {
                            store.deleteAsset(id: asset.id)
                            dismiss()
                        }
                        Button("取消", role: .cancel) {}
                    }
                    .onChange(of: pickedPhoto) { _, item in
                        guard let item else { return }
                        Task {
                            if let data = try? await item.loadTransferable(type: Data.self) {
                                store.addPhoto(toAsset: asset.id, data: data)
                            }
                            pickedPhoto = nil
                        }
                    }
                } else {
                    ContentUnavailableView("找不到该资产档案", systemImage: "sofa")
                }
            }
        }
    }
}

struct HomeAssetEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    @State private var draft: HomeAsset
    let isNew: Bool
    let onSave: (HomeAsset) -> Void

    init(store: HomeTwinStore, existing: HomeAsset?, defaultRoomID: String? = nil, onSave: @escaping (HomeAsset) -> Void) {
        self.store = store
        self.isNew = existing == nil
        self.onSave = onSave
        if let existing {
            _draft = State(initialValue: existing)
        } else {
            let roomID = defaultRoomID ?? store.archive.rooms.first?.id ?? "living"
            _draft = State(initialValue: HomeAsset(
                id: "asset-\(UUID().uuidString.prefix(8))",
                name: "",
                category: .furniture,
                roomID: roomID,
                dataState: .verified,
                brand: "",
                model: "",
                dimensions: "",
                price: "",
                material: "",
                color: "",
                purchaseChannel: "",
                experience: "",
                relocationReuse: "",
                reuseVerdict: .pending,
                placement: nil,
                linkedDesignIDs: [],
                photoFilenames: []
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("资产名称（必填，如：餐桌）", text: $draft.name)
                    Picker("资产分类", selection: $draft.category) {
                        ForEach(HomeAssetCategory.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("所属房间", selection: $draft.roomID) {
                        ForEach(store.archive.rooms) { Text($0.name).tag($0.id) }
                    }
                    Picker("数据状态", selection: $draft.dataState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                }
                Section("规格与采购（非必填，可留空）") {
                    TextField("品牌", text: $draft.brand)
                    TextField("型号", text: $draft.model)
                    TextField("长 × 宽 × 高（如 180 × 90 × 75 cm）", text: $draft.dimensions)
                    TextField("购买价格", text: $draft.price)
                    TextField("材质", text: $draft.material)
                    TextField("颜色", text: $draft.color)
                    TextField("购买渠道", text: $draft.purchaseChannel)
                }
                Section("使用体验与未来复用") {
                    Picker("搬迁复用结论", selection: $draft.reuseVerdict) {
                        ForEach(ReuseVerdict.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("使用体验、优缺点、是否值得复购", text: $draft.experience, axis: .vertical).lineLimit(2...6)
                    TextField("未来换房复用建议与空间要求", text: $draft.relocationReuse, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(isNew ? "新增住宅资产" : "编辑资产")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 3. Design Experience Detail & Editor Sheet (7 Unified Fields)

struct HomeDesignDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    let designID: String
    let onOpenRoom: (String) -> Void
    let onOpenAsset: (String) -> Void

    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var item: HomeDesignExperience? { store.design(id: designID) }

    var body: some View {
        NavigationStack {
            Group {
                if let item {
                    ScrollView {
                        VStack(alignment: .leading, spacing: HomeStyle.gap) {
                            TactileCard(padding: 18, spacing: 10, ambientGlow: item.reuseIntent.tint, isElevated: true) {
                                HStack {
                                    Text(item.title)
                                        .font(.title3.weight(.semibold))
                                    Spacer()
                                    Text(item.reuseIntent.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(item.reuseIntent.tint)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(item.reuseIntent.tint.opacity(0.14), in: Capsule())
                                }
                                Text(item.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }

                            // Real case photos
                            TactileCard(padding: 16, spacing: 10) {
                                TactileSectionHeader(title: "真实案例影像", symbol: "photo.stack", tint: MetaSelfStyle.violet) {
                                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                        Label("添加案例照", systemImage: "plus")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .tactileRecessed(radius: 10)
                                    }
                                }
                                if item.photoFilenames.isEmpty {
                                    Text("可离线导入当前住宅中的真实照片作为此设计原则的案例对照。")
                                        .font(.footnote)
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                } else {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 10) {
                                            ForEach(item.photoFilenames, id: \.self) { file in
                                                if let img = store.loadImage(named: file) {
                                                    Image(uiImage: img)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: 156, height: 112)
                                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Structured Knowledge Fields
                            TactileCard(padding: 16, spacing: 12) {
                                designFieldBlock("设计原则", text: item.principle, tint: MetaSelfStyle.ink)
                                Divider().overlay(MetaSelfStyle.border)
                                designFieldBlock("适用条件", text: item.applicableCondition, tint: MetaSelfStyle.info)
                                Divider().overlay(MetaSelfStyle.border)
                                designFieldBlock("实际优点", text: item.pros, tint: MetaSelfStyle.mint)
                                Divider().overlay(MetaSelfStyle.border)
                                designFieldBlock("实际缺点", text: item.cons, tint: MetaSelfStyle.amber)
                            }

                            // Linked Rooms & Assets
                            let rooms = store.archive.rooms.filter { item.linkedRoomIDs.contains($0.id) }
                            let assets = store.archive.assets.filter { item.linkedAssetIDs.contains($0.id) || $0.linkedDesignIDs.contains(item.id) }
                            if !rooms.isEmpty || !assets.isEmpty {
                                TactileCard(padding: 16, spacing: 10) {
                                    TactileSectionHeader(title: "在本住宅的应用", symbol: "link", tint: MetaSelfStyle.coral) { EmptyView() }
                                    if !rooms.isEmpty {
                                        Text("应用空间").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary)
                                        FlowTagStack(items: rooms.map(\.name)) { name in
                                            if let r = rooms.first(where: { $0.name == name }) {
                                                dismiss()
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onOpenRoom(r.id) }
                                            }
                                        }
                                    }
                                    if !assets.isEmpty {
                                        Text("关联物品").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary)
                                        FlowTagStack(items: assets.map(\.name)) { name in
                                            if let a = assets.first(where: { $0.name == name }) {
                                                dismiss()
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onOpenAsset(a.id) }
                                            }
                                        }
                                    }
                                }
                            }

                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Text("删除此设计经验")
                                    .font(.footnote.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .tactileRecessed(radius: 14)
                            }
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 32)
                    }
                    .scrollIndicators(.hidden)
                    .metaselfSurface()
                    .navigationTitle("设计经验")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("编辑") { editing = true } }
                        ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
                    }
                    .sheet(isPresented: $editing) {
                        HomeDesignEditorSheet(existing: item) { store.saveDesign($0) }
                    }
                    .confirmationDialog("删除「\(item.title)」？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("确认删除", role: .destructive) {
                            store.deleteDesign(id: item.id)
                            dismiss()
                        }
                        Button("取消", role: .cancel) {}
                    }
                    .onChange(of: pickedPhoto) { _, picked in
                        guard let picked else { return }
                        Task {
                            if let data = try? await picked.loadTransferable(type: Data.self) {
                                store.addPhoto(toDesign: item.id, data: data)
                            }
                            pickedPhoto = nil
                        }
                    }
                } else {
                    ContentUnavailableView("找不到该设计经验", systemImage: "sparkles")
                }
            }
        }
    }

    private func designFieldBlock(_ title: String, text: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(text.isEmpty ? "待补充" : text)
                .font(.subheadline)
                .foregroundStyle(text.isEmpty ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
        }
    }
}

struct HomeDesignEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HomeDesignExperience
    let isNew: Bool
    let onSave: (HomeDesignExperience) -> Void

    init(existing: HomeDesignExperience?, onSave: @escaping (HomeDesignExperience) -> Void) {
        self.isNew = existing == nil
        self.onSave = onSave
        if let existing {
            _draft = State(initialValue: existing)
        } else {
            _draft = State(initialValue: HomeDesignExperience(
                id: "design-\(UUID().uuidString.prefix(8))",
                title: "",
                summary: "",
                principle: "",
                applicableCondition: "",
                pros: "",
                cons: "",
                reuseIntent: .keepUsing,
                linkedRoomIDs: [],
                linkedAssetIDs: [],
                photoFilenames: []
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("核心摘要") {
                    TextField("设计名称（如：墙柜一体化）", text: $draft.title)
                    TextField("一句话概括", text: $draft.summary, axis: .vertical).lineLimit(2...4)
                    Picker("复用意愿", selection: $draft.reuseIntent) {
                        ForEach(DesignReuseIntent.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section("经验沉淀") {
                    TextField("设计原则（为什么这样设计）", text: $draft.principle, axis: .vertical).lineLimit(2...5)
                    TextField("适用条件（什么房屋适合）", text: $draft.applicableCondition, axis: .vertical).lineLimit(2...4)
                    TextField("实际优点", text: $draft.pros, axis: .vertical).lineLimit(2...4)
                    TextField("实际缺点", text: $draft.cons, axis: .vertical).lineLimit(2...4)
                }
            }
            .navigationTitle(isNew ? "新增设计经验" : "编辑设计经验")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 4. Color Swatch Editor Sheet

struct HomeColorSwatchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HomeColorSwatch
    let isNew: Bool
    let onSave: (HomeColorSwatch) -> Void
    let onDelete: (() -> Void)?

    init(existing: HomeColorSwatch?, onSave: @escaping (HomeColorSwatch) -> Void, onDelete: (() -> Void)? = nil) {
        self.isNew = existing == nil
        self.onSave = onSave
        self.onDelete = onDelete
        if let existing {
            _draft = State(initialValue: existing)
        } else {
            _draft = State(initialValue: HomeColorSwatch(
                id: "color-\(UUID().uuidString.prefix(8))",
                name: "",
                areaRole: "",
                hex: "#E9E4DA",
                proportionPercent: 10,
                pairingNote: "",
                dataState: .estimated
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(homeHex: draft.hex))
                            .frame(width: 58, height: 58)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
                            }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(draft.name.isEmpty ? "色板预览" : draft.name)
                                .font(.headline)
                            Text("\(draft.hex.uppercased()) · \(draft.areaRole.isEmpty ? "未指定区域" : draft.areaRole)")
                                .font(.caption.monospaced())
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("色板信息") {
                    TextField("色彩名称（如：暖白）", text: $draft.name)
                    TextField("适用区域（如：墙面 / 柜体）", text: $draft.areaRole)
                    TextField("十六进制色号（如 #E9E4DA）", text: $draft.hex)
                        .textInputAutocapitalization(.characters)
                    Stepper("视觉占比：\(draft.proportionPercent)%", value: $draft.proportionPercent, in: 1...100)
                    Picker("色号状态", selection: $draft.dataState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                    TextField("搭配关系与选材备注", text: $draft.pairingNote, axis: .vertical).lineLimit(2...5)
                }
                if !isNew, let onDelete {
                    Section {
                        Button("删除此色板", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "新增色彩" : "色彩详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 5. Living Review Editor Sheet

struct HomeLivingReviewEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    @State private var draft: HomeLivingReview
    let isNew: Bool
    let onSave: (HomeLivingReview) -> Void
    let onDelete: (() -> Void)?

    init(
        store: HomeTwinStore,
        existing: HomeLivingReview?,
        defaultCategory: LivingReviewCategory = .keep,
        onSave: @escaping (HomeLivingReview) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.store = store
        self.isNew = existing == nil
        self.onSave = onSave
        self.onDelete = onDelete
        if let existing {
            _draft = State(initialValue: existing)
        } else {
            _draft = State(initialValue: HomeLivingReview(
                id: "review-\(UUID().uuidString.prefix(8))",
                category: defaultCategory,
                title: "",
                detail: "",
                roomID: nil,
                createdAt: Date()
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("复盘分类") {
                    Picker("结论", selection: $draft.category) {
                        ForEach(LivingReviewCategory.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("关联房间（可选）", selection: $draft.roomID) {
                        Text("全屋通用").tag(String?.none)
                        ForEach(store.archive.rooms) { room in
                            Text(room.name).tag(String?.some(room.id))
                        }
                    }
                }
                Section("真实居住体验") {
                    TextField("标题", text: $draft.title)
                    TextField("具体居住感受与下次装修决策依据", text: $draft.detail, axis: .vertical).lineLimit(3...8)
                }
                if !isNew, let onDelete {
                    Section {
                        Button("删除此复盘", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "记录居住复盘" : "编辑居住复盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 6. Archive Document Detail & Offline Media Importer Sheet

struct HomeDocumentDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    let documentID: String
    let onOpenRoom: (String) -> Void
    let onOpenAsset: (String) -> Void

    @State private var pickedPhoto: PhotosPickerItem?
    @State private var pickedVideo: PhotosPickerItem?
    @State private var importingFile = false
    @State private var importError: String?
    @State private var confirmingDelete = false

    private var doc: HomeArchiveDocument? { store.document(id: documentID) }

    var body: some View {
        NavigationStack {
            Group {
                if let doc {
                    ScrollView {
                        VStack(alignment: .leading, spacing: HomeStyle.gap) {
                            TactileCard(padding: 18, spacing: 8, ambientGlow: MetaSelfStyle.info, isElevated: true) {
                                HStack(spacing: 10) {
                                    HomeGlowIcon(symbol: doc.kind.symbol, tint: MetaSelfStyle.info, size: 22)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(doc.title).font(.headline)
                                            DataStateBadge(state: doc.dataState)
                                        }
                                        Text("\(doc.kind.title) · \(doc.subtitle)")
                                            .font(.caption)
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                    }
                                    Spacer()
                                }
                                if !doc.note.isEmpty {
                                    Text(doc.note)
                                        .font(.subheadline)
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                }
                            }

                            // Offline Media Preview (Photo / Video / File)
                            mediaPreviewCard(doc)

                            // Linked Room & Asset
                            if doc.roomID != nil || doc.assetID != nil {
                                TactileCard(padding: 16, spacing: 8) {
                                    TactileSectionHeader(title: "关联对象", symbol: "link", tint: MetaSelfStyle.coral) { EmptyView() }
                                    if let room = store.room(id: doc.roomID) {
                                        Button {
                                            dismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onOpenRoom(room.id) }
                                        } label: {
                                            HStack {
                                                Label("房间：\(room.name)", systemImage: room.symbol)
                                                    .font(.subheadline.weight(.medium))
                                                Spacer()
                                                TactileChevronBadge()
                                            }
                                            .padding(10)
                                            .tactileRecessed(radius: 12)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    if let asset = store.asset(id: doc.assetID) {
                                        Button {
                                            dismiss()
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onOpenAsset(asset.id) }
                                        } label: {
                                            HStack {
                                                Label("资产：\(asset.name)", systemImage: asset.category.symbol)
                                                    .font(.subheadline.weight(.medium))
                                                Spacer()
                                                TactileChevronBadge()
                                            }
                                            .padding(10)
                                            .tactileRecessed(radius: 12)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            // Offline Import / Replace Actions (ALWAYS enabled offline!)
                            TactileCard(padding: 16, spacing: 10) {
                                TactileSectionHeader(title: "本机离线导入 / 替换素材", symbol: "tray.and.arrow.down", tint: MetaSelfStyle.amber) { EmptyView() }
                                if let importError {
                                    Text(importError).font(.caption).foregroundStyle(MetaSelfStyle.hardwareRed)
                                }
                                HStack(spacing: 8) {
                                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                        Label("导入图片", systemImage: "photo")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .tactileRecessed(radius: 12)
                                    }
                                    PhotosPicker(selection: $pickedVideo, matching: .videos) {
                                        Label("导入视频", systemImage: "video")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .tactileRecessed(radius: 12)
                                    }
                                    Button {
                                        importingFile = true
                                    } label: {
                                        Label("导入文件", systemImage: "doc")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .tactileRecessed(radius: 12)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Text("所有照片、视频与图纸均直接加密保存在本机，无需联网即可导入和查看。")
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.muted)
                            }

                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Text("删除此档案记录")
                                    .font(.footnote.weight(.medium))
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .tactileRecessed(radius: 14)
                            }
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 32)
                    }
                    .scrollIndicators(.hidden)
                    .metaselfSurface()
                    .navigationTitle("原始资料")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
                    }
                    .onChange(of: pickedPhoto) { _, item in
                        guard let item else { return }
                        Task {
                            do {
                                if let data = try await item.loadTransferable(type: Data.self) {
                                    let file = try store.saveImageData(data, preferredExtension: "jpg")
                                    store.attachMedia(toDocument: doc.id, filename: file, ext: "jpg")
                                    importError = nil
                                }
                            } catch {
                                importError = "图片导入失败：\(error.localizedDescription)"
                            }
                            pickedPhoto = nil
                        }
                    }
                    .onChange(of: pickedVideo) { _, item in
                        guard let item else { return }
                        Task {
                            do {
                                if let video = try await item.loadTransferable(type: ImportedVideoFile.self) {
                                    let saved = try store.importMediaFile(from: video.url, fallbackExtension: "mov")
                                    store.attachMedia(toDocument: doc.id, filename: saved.filename, ext: saved.ext)
                                    importError = nil
                                }
                            } catch {
                                importError = "视频导入失败：\(error.localizedDescription)"
                            }
                            pickedVideo = nil
                        }
                    }
                    .fileImporter(
                        isPresented: $importingFile,
                        allowedContentTypes: [.image, .movie, .pdf, .data]
                    ) { result in
                        switch result {
                        case let .success(url):
                            do {
                                let saved = try store.importMediaFile(from: url)
                                store.attachMedia(toDocument: doc.id, filename: saved.filename, ext: saved.ext)
                                importError = nil
                            } catch {
                                importError = "文件保存失败：\(error.localizedDescription)"
                            }
                        case let .failure(error):
                            importError = error.localizedDescription
                        }
                    }
                    .confirmationDialog("删除「\(doc.title)」？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("确认删除", role: .destructive) {
                            store.deleteDocument(id: doc.id)
                            dismiss()
                        }
                        Button("取消", role: .cancel) {}
                    }
                } else {
                    ContentUnavailableView("找不到该资料", systemImage: "doc")
                }
            }
        }
    }

    @ViewBuilder
    private func mediaPreviewCard(_ doc: HomeArchiveDocument) -> some View {
        if let url = store.mediaURL(for: doc.localFilename) {
            let ext = (doc.fileExtension ?? url.pathExtension).lowercased()
            TactileCard(padding: 12, spacing: 8) {
                if ["mov", "mp4", "m4v"].contains(ext) {
                    VideoPlayer(player: AVPlayer(url: url))
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else if let image = store.loadImage(named: doc.localFilename) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "doc.fill")
                            .font(.title2)
                            .foregroundStyle(MetaSelfStyle.info)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(url.lastPathComponent).font(.subheadline.weight(.medium))
                            Text("已离线存档于本机沙盒").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Spacer()
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                                .padding(8)
                                .tactileRecessed(radius: 10)
                        }
                    }
                    .padding(6)
                }
            }
        } else {
            TactileCard(padding: 16, spacing: 6) {
                Label("尚未关联本机实体文件", systemImage: "tray")
                    .font(.subheadline.weight(.medium))
                Text("点击下方「导入图片 / 视频 / 文件」即可将你的真实实拍素材离线归档到此条目。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }
}

struct HomeDocumentAddSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore

    @State private var title = ""
    @State private var kind: ArchiveDocumentKind = .photo
    @State private var subtitle = ""
    @State private var note = ""
    @State private var roomID: String? = nil
    @State private var assetID: String? = nil
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var pickedVideo: PhotosPickerItem?
    @State private var importingFile = false
    @State private var stagedFilename: String?
    @State private var stagedExt: String?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("资料信息") {
                    TextField("标题（如：水电走向全景图）", text: $title)
                    Picker("资料类型", selection: $kind) {
                        ForEach(ArchiveDocumentKind.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("简短说明（可选）", text: $subtitle)
                    TextField("详细备注（可选）", text: $note, axis: .vertical).lineLimit(2...5)
                }
                Section("关联到房间或资产（避免杂乱）") {
                    Picker("关联房间", selection: $roomID) {
                        Text("不限房间").tag(String?.none)
                        ForEach(store.archive.rooms) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    Picker("关联资产", selection: $assetID) {
                        Text("不关联单品").tag(String?.none)
                        ForEach(store.archive.assets) { Text($0.name).tag(String?.some($0.id)) }
                    }
                }
                Section("附件（离线即传即存）") {
                    if let stagedFilename {
                        Label("已导入附件：\(stagedFilename)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(MetaSelfStyle.mint)
                    }
                    PhotosPicker("从相册选择图片", selection: $pickedPhoto, matching: .images)
                    PhotosPicker("从相册选择视频", selection: $pickedVideo, matching: .videos)
                    Button("从「文件」选择 PDF 或图纸") { importingFile = true }
                    if let errorText {
                        Text(errorText).font(.caption).foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                }
            }
            .navigationTitle("新增原始资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let doc = HomeArchiveDocument(
                            id: "doc-\(UUID().uuidString.prefix(8))",
                            title: cleanTitle,
                            kind: kind,
                            subtitle: subtitle.isEmpty ? kind.title : subtitle,
                            note: note,
                            dataState: stagedFilename != nil ? .verified : .pending,
                            roomID: roomID,
                            assetID: assetID,
                            localFilename: stagedFilename,
                            fileExtension: stagedExt,
                            createdAt: Date()
                        )
                        store.saveDocument(doc)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    do {
                        if let data = try await item.loadTransferable(type: Data.self) {
                            stagedFilename = try store.saveImageData(data, preferredExtension: "jpg")
                            stagedExt = "jpg"
                            errorText = nil
                        }
                    } catch { errorText = error.localizedDescription }
                    pickedPhoto = nil
                }
            }
            .onChange(of: pickedVideo) { _, item in
                guard let item else { return }
                Task {
                    do {
                        if let video = try await item.loadTransferable(type: ImportedVideoFile.self) {
                            let saved = try store.importMediaFile(from: video.url, fallbackExtension: "mov")
                            stagedFilename = saved.filename
                            stagedExt = saved.ext
                            kind = .video
                            errorText = nil
                        }
                    } catch { errorText = error.localizedDescription }
                    pickedVideo = nil
                }
            }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: [.image, .movie, .pdf, .data]) { result in
                if case let .success(url) = result {
                    do {
                        let saved = try store.importMediaFile(from: url)
                        stagedFilename = saved.filename
                        stagedExt = saved.ext
                        errorText = nil
                    } catch { errorText = error.localizedDescription }
                }
            }
        }
    }
}

// MARK: - 7. Home Profile & Cover Editor Sheet

struct HomeProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    @State private var draft: HomeProfile
    @State private var tagsText: String
    @State private var pickedCover: PhotosPickerItem?

    init(store: HomeTwinStore) {
        self.store = store
        _draft = State(initialValue: store.archive.profile)
        _tagsText = State(initialValue: store.archive.profile.styleTags.joined(separator: " / "))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("住宅封面") {
                    if let cover = store.loadImage(named: store.archive.profile.coverPhotoFilename) {
                        Image(uiImage: cover)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    PhotosPicker("更换住宅封面照片（离线可用）", selection: $pickedCover, matching: .images)
                }
                Section("住宅基本信息") {
                    TextField("住宅名称", text: $draft.name)
                    TextField("住宅类型", text: $draft.residenceType)
                    TextField("建筑面积", text: $draft.areaSummary)
                    Picker("面积状态", selection: $draft.areaState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                    TextField("户型", text: $draft.layoutSummary)
                    Picker("户型状态", selection: $draft.layoutState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                    TextField("实际层高", text: $draft.ceilingHeight)
                    Picker("层高状态", selection: $draft.ceilingHeightState) {
                        ForEach(DataVerificationState.allCases) { Text($0.label).tag($0) }
                    }
                    TextField("装修时间", text: $draft.renovationTime)
                    TextField("装修总成本", text: $draft.totalCost)
                }
                Section("住宅设计风格") {
                    TextField("风格名称", text: $draft.styleName)
                    TextField("风格标签（用 / 分隔）", text: $tagsText)
                    TextField("风格说明", text: $draft.styleDescription, axis: .vertical).lineLimit(2...5)
                }
            }
            .navigationTitle("编辑住宅信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var finalDraft = draft
                        finalDraft.coverPhotoFilename = store.archive.profile.coverPhotoFilename
                        finalDraft.styleTags = tagsText
                            .split(whereSeparator: { $0 == "/" || $0 == "、" || $0 == "," || $0 == "，" })
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        store.updateProfile(finalDraft)
                        dismiss()
                    }
                }
            }
            .onChange(of: pickedCover) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        store.setCoverPhoto(data)
                    }
                    pickedCover = nil
                }
            }
        }
    }
}

// MARK: - Responsive Flow Tag Layout

struct FlowTagStack: View {
    let items: [String]
    var onTap: ((String) -> Void)? = nil

    var body: some View {
        WrappingHStack(spacing: 6, lineSpacing: 6) {
            ForEach(items, id: \.self) { text in
                if let onTap {
                    Button {
                        onTap(text)
                    } label: {
                        tagLabel(text)
                    }
                    .buttonStyle(.plain)
                } else {
                    tagLabel(text)
                }
            }
        }
    }

    private func tagLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(MetaSelfStyle.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .tactileRecessed(radius: 10)
    }
}

struct WrappingHStack: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += rowHeight + lineSpacing
                rowHeight = 0
            }
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
