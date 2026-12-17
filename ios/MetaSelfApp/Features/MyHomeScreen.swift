import SwiftUI

private struct SheetStringID: Identifiable {
    let id: String
}

private struct AddAssetRequest: Identifiable {
    let id = UUID()
    let roomID: String?
}

@MainActor
struct MyHomeScreen: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var store: HomeTwinStore

    // Top-level Tab (default: 空间)
    @State private var selectedTab: HomeTwinTab = .space

    // Space tab state
    @State private var floorPlanLayer: FloorPlanLayer = .architectural
    @State private var floorPlanVersion: FloorPlanVersion = .calibrated
    @State private var showingFullScreenFloorPlan = false
    @State private var showing3DRoam = false

    // Assets tab filters (no second tab layer)
    @State private var selectedAssetCategory: HomeAssetCategory? = nil
    @State private var selectedAssetRoomID: String? = nil

    // Design tab review filter
    @State private var selectedReviewCategory: LivingReviewCategory? = nil

    // Archive checklist quick-add
    @State private var newChecklistTitle = ""
    @State private var newChecklistPriority: ChecklistPriority = .p1
    @State private var showingAddChecklist = false

    // Shared cross-tab modal sheets (Single Source of Truth)
    @State private var activeRoom: SheetStringID?
    @State private var activeAsset: SheetStringID?
    @State private var activeDesign: SheetStringID?
    @State private var activeDocument: SheetStringID?
    @State private var addAssetRequest: AddAssetRequest?
    @State private var showingAddDesign = false
    @State private var editingSwatch: HomeColorSwatch?
    @State private var showingAddSwatch = false
    @State private var editingReview: HomeLivingReview?
    @State private var showingAddReview = false
    @State private var showingAddDocument = false
    @State private var showingProfileEditor = false

    init(scope: String) {
        _store = State(initialValue: HomeTwinStore.shared(for: scope))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                // Full residential cover header — collapses away cleanly as you scroll
                coverHeaderCard
                    .padding(.horizontal, HomeStyle.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 10)

                Section {
                    VStack(alignment: .leading, spacing: HomeStyle.gap) {
                        if let error = store.lastError {
                            TactileStatusBanner(errorText: error)
                        }
                        switch selectedTab {
                        case .space:
                            spaceTabContent
                        case .assets:
                            assetsTabContent
                        case .design:
                            designTabContent
                        case .archive:
                            archiveTabContent
                        }
                    }
                    .padding(.horizontal, HomeStyle.gutter)
                    .padding(.top, 10)
                    .padding(.bottom, 36)
                } header: {
                    stickyTabHeader
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("我的住宅")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑住宅信息", systemImage: "slider.horizontal.3") {
                    showingProfileEditor = true
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("myhome-edit-profile")
            }
        }
        // Full-screen interactive viewers
        .fullScreenCover(isPresented: $showingFullScreenFloorPlan) {
            HomeFloorPlanFullScreenView(
                store: store,
                layer: $floorPlanLayer,
                version: $floorPlanVersion,
                onSelectRoom: { activeRoom = SheetStringID(id: $0) },
                onSelectAsset: { activeAsset = SheetStringID(id: $0) }
            )
        }
        .fullScreenCover(isPresented: $showing3DRoam) {
            Home3DRoamFullScreenView(
                store: store,
                onOpenAssetDetail: { activeAsset = SheetStringID(id: $0) },
                onOpenRoomDetail: { activeRoom = SheetStringID(id: $0) }
            )
        }
        // Unified cross-tab detail sheets
        .sheet(item: $activeRoom) { item in
            HomeRoomDetailSheet(
                store: store,
                roomID: item.id,
                onOpenAsset: { activeAsset = SheetStringID(id: $0) },
                onOpenDesign: { activeDesign = SheetStringID(id: $0) },
                onOpenDocument: { activeDocument = SheetStringID(id: $0) },
                onAddAssetForRoom: { addAssetRequest = AddAssetRequest(roomID: $0) }
            )
        }
        .sheet(item: $activeAsset) { item in
            HomeAssetDetailSheet(
                store: store,
                assetID: item.id,
                onOpenRoom: { activeRoom = SheetStringID(id: $0) },
                onOpenDesign: { activeDesign = SheetStringID(id: $0) },
                onOpenDocument: { activeDocument = SheetStringID(id: $0) }
            )
        }
        .sheet(item: $activeDesign) { item in
            HomeDesignDetailSheet(
                store: store,
                designID: item.id,
                onOpenRoom: { activeRoom = SheetStringID(id: $0) },
                onOpenAsset: { activeAsset = SheetStringID(id: $0) }
            )
        }
        .sheet(item: $activeDocument) { item in
            HomeDocumentDetailSheet(
                store: store,
                documentID: item.id,
                onOpenRoom: { activeRoom = SheetStringID(id: $0) },
                onOpenAsset: { activeAsset = SheetStringID(id: $0) }
            )
        }
        // Creation / editor sheets
        .sheet(item: $addAssetRequest) { request in
            HomeAssetEditorSheet(store: store, existing: nil, defaultRoomID: request.roomID) { asset in
                store.saveAsset(asset)
            }
        }
        .sheet(isPresented: $showingAddDesign) {
            HomeDesignEditorSheet(existing: nil) { design in
                store.saveDesign(design)
            }
        }
        .sheet(item: $editingSwatch) { swatch in
            HomeColorSwatchSheet(
                existing: swatch,
                onSave: { store.saveColorSwatch($0) },
                onDelete: { store.deleteColorSwatch(id: swatch.id) }
            )
        }
        .sheet(isPresented: $showingAddSwatch) {
            HomeColorSwatchSheet(existing: nil, onSave: { store.saveColorSwatch($0) })
        }
        .sheet(item: $editingReview) { review in
            HomeLivingReviewEditorSheet(
                store: store,
                existing: review,
                onSave: { store.saveLivingReview($0) },
                onDelete: { store.deleteLivingReview(id: review.id) }
            )
        }
        .sheet(isPresented: $showingAddReview) {
            HomeLivingReviewEditorSheet(
                store: store,
                existing: nil,
                defaultCategory: selectedReviewCategory ?? .keep,
                onSave: { store.saveLivingReview($0) }
            )
        }
        .sheet(isPresented: $showingAddDocument) {
            HomeDocumentAddSheet(store: store)
        }
        .sheet(isPresented: $showingProfileEditor) {
            HomeProfileEditorSheet(store: store)
        }
    }

    // MARK: - Collapsible Cover Header & Sticky Tab Bar

    private var coverHeaderCard: some View {
        let profile = store.archive.profile
        return Button {
            showingProfileEditor = true
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let coverImage = store.loadImage(named: profile.coverPhotoFilename) {
                    Image(uiImage: coverImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: dynamicType.isAccessibilitySize ? 196 : 162)
                        .clipped()
                } else {
                    warmMinimalistCoverBackdrop
                        .frame(height: dynamicType.isAccessibilitySize ? 196 : 162)
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.06),
                        Color.black.opacity(0.56)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(profile.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .accessibilityIdentifier("myhome-cover-title")
                        Spacer()
                        Text("\(store.archive.rooms.count) 空间 · \(store.archive.assets.count) 资产")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.32), in: Capsule())
                    }

                    Text("\(profile.areaSummary) · \(profile.styleName)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.92))

                    Text("\(profile.layoutSummary) · 个人空间数字档案")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.76))
                }
                .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: HomeStyle.canvasRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HomeStyle.canvasRadius, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08),
                        lineWidth: 0.75
                    )
            }
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel("住宅封面 \(profile.name)，\(profile.areaSummary)")
    }

    private var warmMinimalistCoverBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(homeHex: "#E9E4DA"),
                    Color(homeHex: "#C3B7A6"),
                    Color(homeHex: "#8D735E")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // Subtle architectural elevation geometry lines
            Canvas { context, size in
                let line = Color.white.opacity(0.24)
                var path = Path()
                path.addRect(CGRect(x: size.width * 0.56, y: 18, width: size.width * 0.36, height: size.height * 0.62))
                path.move(to: CGPoint(x: size.width * 0.72, y: 18))
                path.addLine(to: CGPoint(x: size.width * 0.72, y: 18 + size.height * 0.62))
                path.move(to: CGPoint(x: size.width * 0.56, y: 18 + size.height * 0.34))
                path.addLine(to: CGPoint(x: size.width * 0.92, y: 18 + size.height * 0.34))
                context.stroke(path, with: .color(line), lineWidth: 1.2)

                let arc = Path(ellipseIn: CGRect(x: size.width * 0.62, y: 36, width: 48, height: 48))
                context.fill(arc, with: .color(Color.white.opacity(0.14)))
            }
        }
    }

    private var stickyTabHeader: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: HomeTwinTab.allCases,
                selection: selectedTab,
                title: \.title,
                dotColor: \.accent,
                identifier: { "myhome-tab-\($0.rawValue)" },
                containerIdentifier: "myhome-tabs"
            ) { tab in
                selectedTab = tab
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 8)
        }
        .background(MetaSelfStyle.background.opacity(0.96))
    }

    // MARK: - TAB 1: 空间

    private var spaceTabContent: some View {
        VStack(alignment: .leading, spacing: HomeStyle.gap) {
            HomeFloorPlanCard(
                store: store,
                layer: $floorPlanLayer,
                version: $floorPlanVersion,
                onOpenFullScreen: { showingFullScreenFloorPlan = true },
                onSelectRoom: { activeRoom = SheetStringID(id: $0) },
                onSelectAsset: { activeAsset = SheetStringID(id: $0) }
            )

            Home3DPreviewCard(store: store) {
                showing3DRoam = true
            }

            // Room Dossiers Grid
            TactileCard(padding: 16, spacing: 12) {
                TactileSectionHeader(title: "房间档案", symbol: "door.left.hand.open", tint: MetaSelfStyle.coral) {
                    Text("\(store.archive.rooms.count) 个空间")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }

                let columns = Array(
                    repeating: GridItem(.flexible(), spacing: 10),
                    count: dynamicType.isAccessibilitySize ? 1 : 2
                )
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(store.archive.rooms) { room in
                        roomGridTile(room)
                    }
                }
            }
        }
    }

    private func roomGridTile(_ room: HomeRoom) -> some View {
        let assetCount = store.assets(in: room.id).count
        return Button {
            activeRoom = SheetStringID(id: room.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HomeGlowIcon(symbol: room.symbol, tint: room.zone.tint, size: 16)
                    Spacer()
                    DataStateBadge(state: room.areaState)
                }
                Text(room.name)
                    .font(.headline)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineLimit(1)
                Text("\(room.zone.title) · \(assetCount) 件资产")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tactileRecessed(radius: 14)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("myhome-room-card-\(room.id)")
    }

    // MARK: - TAB 2: 资产

    private var filteredAssets: [HomeAsset] {
        store.archive.assets.filter { asset in
            let matchCategory = selectedAssetCategory == nil || asset.category == selectedAssetCategory
            let matchRoom = selectedAssetRoomID == nil || asset.roomID == selectedAssetRoomID
            return matchCategory && matchRoom
        }
    }

    private var assetsTabContent: some View {
        VStack(alignment: .leading, spacing: HomeStyle.gap) {
            // Single-layer filters (Category pills + Room menu + Add button)
            TactileCard(padding: 14, spacing: 10, ambientGlow: MetaSelfStyle.amber, isElevated: true) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("住宅长期资产")
                            .font(.headline)
                        Text("沉淀家具、家电、固定设施与装修材料的尺寸和换房复用价值")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    Spacer()
                    Button {
                        addAssetRequest = AddAssetRequest(roomID: selectedAssetRoomID)
                    } label: {
                        Label("新增", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(MetaSelfStyle.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("myhome-asset-add")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部 (\(store.archive.assets.count))", isSelected: selectedAssetCategory == nil) {
                            selectedAssetCategory = nil
                        }
                        ForEach(HomeAssetCategory.allCases) { cat in
                            let count = store.archive.assets.filter { $0.category == cat }.count
                            filterChip(title: "\(cat.title) (\(count))", isSelected: selectedAssetCategory == cat) {
                                selectedAssetCategory = cat
                            }
                            .accessibilityIdentifier("myhome-asset-cat-\(cat.rawValue)")
                        }
                    }
                }

                HStack {
                    Menu {
                        Button("全部房间") { selectedAssetRoomID = nil }
                        ForEach(store.archive.rooms) { room in
                            Button {
                                selectedAssetRoomID = room.id
                            } label: {
                                if selectedAssetRoomID == room.id {
                                    Label(room.name, systemImage: "checkmark")
                                } else {
                                    Text(room.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.caption)
                            Text("按房间筛选：\(store.room(id: selectedAssetRoomID)?.name ?? "全部房间")")
                                .font(.caption.weight(.medium))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .tactileRecessed(radius: 10)
                    }
                    Spacer()
                    Text("共 \(filteredAssets.count) 项")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }

            if filteredAssets.isEmpty {
                TactileCard(padding: 20, spacing: 8) {
                    Text("当前筛选条件下暂无资产记录")
                        .font(.subheadline.weight(.medium))
                    Text("可切换筛选条件，或点击右上角「新增」记录家具、家电、定制设施与装修材料。")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(filteredAssets) { asset in
                        assetRowCard(asset)
                    }
                }
            }
        }
    }

    private func assetRowCard(_ asset: HomeAsset) -> some View {
        let roomName = store.room(id: asset.roomID)?.name ?? "未分类"
        return Button {
            activeAsset = SheetStringID(id: asset.id)
        } label: {
            TactileCard(padding: 14, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    HomeGlowIcon(symbol: asset.category.symbol, tint: asset.category.tint, size: 18)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(asset.name)
                                .font(.headline)
                                .foregroundStyle(MetaSelfStyle.ink)
                            DataStateBadge(state: asset.dataState)
                            Spacer()
                            TactileChevronBadge()
                        }
                        Text("\(asset.category.title) · \(roomName)")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)

                        HStack(spacing: 8) {
                            Label(asset.dimensions.isEmpty ? "尺寸待测量" : asset.dimensions, systemImage: "ruler")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(asset.reuseVerdict.title)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(asset.reuseVerdict.tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(asset.reuseVerdict.tint.opacity(0.14), in: Capsule())
                        }
                    }
                }
            }
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("myhome-asset-row-\(asset.id)")
    }

    // MARK: - TAB 3: 设计

    private var designTabContent: some View {
        VStack(alignment: .leading, spacing: HomeStyle.gap) {
            // 6.1 住宅设计风格
            let profile = store.archive.profile
            TactileCard(padding: 16, spacing: 12, ambientGlow: MetaSelfStyle.violet, isElevated: true) {
                TactileSectionHeader(title: "住宅设计风格", symbol: "sparkles", tint: MetaSelfStyle.violet) {
                    Button("编辑") { showingProfileEditor = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                }

                // 3-panel warm architectural mood strip
                HStack(spacing: 6) {
                    moodPanel(title: "低饱和墙柜", hexTop: "#E9E4DA", hexBottom: "#D9D1C5")
                    moodPanel(title: "隐藏式光影", hexTop: "#DFD5C6", hexBottom: "#C3B7A6")
                    moodPanel(title: "木饰面点缀", hexTop: "#B79881", hexBottom: "#292929")
                }

                Text(profile.styleName)
                    .font(.title3.weight(.semibold))

                FlowTagStack(items: profile.styleTags)

                Text(profile.styleDescription)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            // 6.2 住宅色彩体系
            TactileCard(padding: 16, spacing: 12) {
                TactileSectionHeader(title: "住宅色彩体系", symbol: "swatchpalette", tint: MetaSelfStyle.amber) {
                    Button {
                        showingAddSwatch = true
                    } label: {
                        Label("新增", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .tactileRecessed(radius: 10)
                    }
                    .buttonStyle(.plain)
                }

                // Proportional color ratio bar
                let totalRatio = max(1, store.archive.colorPalette.reduce(0) { $0 + $1.proportionPercent })
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(store.archive.colorPalette) { swatch in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color(homeHex: swatch.hex))
                                .frame(width: max(12, geo.size.width * CGFloat(swatch.proportionPercent) / CGFloat(totalRatio) - 2))
                        }
                    }
                }
                .frame(height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(spacing: 8) {
                    ForEach(store.archive.colorPalette) { swatch in
                        Button {
                            editingSwatch = swatch
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(homeHex: swatch.hex))
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(MetaSelfStyle.border, lineWidth: 0.8)
                                    }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(swatch.name).font(.subheadline.weight(.semibold))
                                        Text("· \(swatch.areaRole)")
                                            .font(.caption)
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                    }
                                    Text("\(swatch.hex.uppercased()) · 约 \(swatch.proportionPercent)%")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                }
                                Spacer()
                                DataStateBadge(state: swatch.dataState)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .tactileRecessed(radius: 12)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("当前色值来自视觉估算，并非经过实际测量的材料色号；实测后点击任意色板更新。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.muted)
            }

            // 6.3 设计语言与设计经验库
            TactileCard(padding: 16, spacing: 10) {
                TactileSectionHeader(title: "设计语言与经验库", symbol: "lightbulb", tint: MetaSelfStyle.coral) {
                    Button {
                        showingAddDesign = true
                    } label: {
                        Label("新增", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .tactileRecessed(radius: 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("myhome-design-add")
                }

                ForEach(store.archive.designPrinciples) { item in
                    Button {
                        activeDesign = SheetStringID(id: item.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(MetaSelfStyle.ink)
                                Spacer()
                                Text(item.reuseIntent.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(item.reuseIntent.tint)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(item.reuseIntent.tint.opacity(0.14), in: Capsule())
                            }
                            Text(item.summary)
                                .font(.footnote)
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .multilineTextAlignment(.leading)
                            Text("适用：\(item.applicableCondition)")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.muted)
                                .lineLimit(1)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .tactileRecessed(radius: 14)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("myhome-design-card-\(item.id)")
                }
            }

            // 6.4 居住复盘
            TactileCard(padding: 16, spacing: 10) {
                TactileSectionHeader(title: "居住复盘", symbol: "arrow.triangle.2.circlepath", tint: MetaSelfStyle.mint) {
                    Button {
                        showingAddReview = true
                    } label: {
                        Label("记录", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .tactileRecessed(radius: 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("myhome-review-add")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip(title: "全部", isSelected: selectedReviewCategory == nil) {
                            selectedReviewCategory = nil
                        }
                        ForEach(LivingReviewCategory.allCases) { cat in
                            filterChip(title: cat.title, isSelected: selectedReviewCategory == cat) {
                                selectedReviewCategory = cat
                            }
                        }
                    }
                }

                let reviews = store.archive.livingReviews.filter {
                    selectedReviewCategory == nil || $0.category == selectedReviewCategory
                }

                if reviews.isEmpty {
                    Text("结合长期真实居住体验，逐步记录值得保留、需要改进和不再采用的设计。")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                } else {
                    ForEach(reviews) { review in
                        Button {
                            editingReview = review
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Image(systemName: review.category.symbol)
                                        .font(.caption)
                                        .foregroundStyle(review.category.tint)
                                    Text(review.category.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(review.category.tint)
                                    if let room = store.room(id: review.roomID) {
                                        Text("· \(room.name)")
                                            .font(.caption)
                                            .foregroundStyle(MetaSelfStyle.secondary)
                                    }
                                    Spacer()
                                }
                                Text(review.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .multilineTextAlignment(.leading)
                                if !review.detail.isEmpty {
                                    Text(review.detail)
                                        .font(.caption)
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .tactileRecessed(radius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func moodPanel(title: String, hexTop: String, hexBottom: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color(homeHex: hexTop), Color(homeHex: hexBottom)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(hexBottom == "#292929" ? .white : Color(red: 0.16, green: 0.14, blue: 0.12))
                .padding(7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - TAB 4: 档案

    private var archiveTabContent: some View {
        VStack(alignment: .leading, spacing: HomeStyle.gap) {
            // 7.1 住宅基本信息
            let p = store.archive.profile
            TactileCard(padding: 16, spacing: 6, ambientGlow: MetaSelfStyle.info, isElevated: true) {
                TactileSectionHeader(title: "住宅基本信息", symbol: "house", tint: MetaSelfStyle.info) {
                    Button("编辑") { showingProfileEditor = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                DetailAttributeRow(label: "住宅名称", value: p.name)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "住宅类型", value: p.residenceType, state: p.residenceTypeState)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "建筑面积", value: p.areaSummary, state: p.areaState)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "户型", value: p.layoutSummary, state: p.layoutState)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "装修风格", value: p.styleName)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "实际层高", value: p.ceilingHeight, state: p.ceilingHeightState)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "装修时间", value: p.renovationTime)
                Divider().overlay(MetaSelfStyle.border)
                DetailAttributeRow(label: "装修总成本", value: p.totalCost)
            }

            // 7.2 原始资料
            TactileCard(padding: 16, spacing: 10) {
                TactileSectionHeader(title: "原始资料", symbol: "folder", tint: MetaSelfStyle.amber) {
                    Button {
                        showingAddDocument = true
                    } label: {
                        Label("导入资料", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .tactileRecessed(radius: 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("myhome-doc-add")
                }

                ForEach(store.archive.documents) { doc in
                    Button {
                        activeDocument = SheetStringID(id: doc.id)
                    } label: {
                        HStack(spacing: 12) {
                            HomeGlowIcon(symbol: doc.kind.symbol, tint: doc.localFilename != nil ? MetaSelfStyle.mint : MetaSelfStyle.info, size: 18)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(doc.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.ink)
                                    DataStateBadge(state: doc.dataState)
                                }
                                Text(doc.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                if let room = store.room(id: doc.roomID) {
                                    Text("关联房间：\(room.name)")
                                        .font(.caption2)
                                        .foregroundStyle(MetaSelfStyle.muted)
                                }
                            }
                            Spacer()
                            TactileChevronBadge()
                        }
                        .padding(12)
                        .tactileRecessed(radius: 14)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("myhome-doc-row-\(doc.id)")
                }

                Text("支持离线归档实拍视频、户型图、测量记录、合同凭证、水电管线图与说明书，并关联至具体房间或资产。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.muted)
            }

            // 7.3 待完善信息（资料完善清单 0/9）
            TactileCard(padding: 16, spacing: 12) {
                TactileSectionHeader(title: "资料完善清单", symbol: "checklist", tint: MetaSelfStyle.coral) {
                    Text("\(store.completedChecklistCount) / \(store.archive.checklist.count)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityIdentifier("myhome-checklist-progress")
                }

                TactileProgressTrack(fraction: store.checklistProgress, tint: MetaSelfStyle.coral)

                ForEach(ChecklistPriority.allCases) { priority in
                    let groupItems = store.archive.checklist.filter { $0.priority == priority }
                    if !groupItems.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(priority.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(priority.tint)
                                .padding(.top, 4)

                            ForEach(groupItems) { item in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    store.toggleChecklist(id: item.id)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(item.isCompleted ? priority.tint : MetaSelfStyle.secondary)
                                        Text(item.title)
                                            .font(.subheadline)
                                            .foregroundStyle(item.isCompleted ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
                                            .strikethrough(item.isCompleted)
                                        Spacer()
                                    }
                                    .padding(.vertical, 6)
                                    .frame(minHeight: 42)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityValue(item.isCompleted ? "已完成" : "待完善")
                                .accessibilityIdentifier("myhome-check-\(item.id)")
                            }
                        }
                    }
                }

                if showingAddChecklist {
                    VStack(spacing: 8) {
                        TextField("输入待补充的住宅资料项", text: $newChecklistTitle)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .tactileRecessed(radius: 12)
                        HStack {
                            Picker("优先级", selection: $newChecklistPriority) {
                                ForEach(ChecklistPriority.allCases) { Text($0.badge).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Button("添加") {
                                store.addChecklistItem(title: newChecklistTitle, priority: newChecklistPriority)
                                newChecklistTitle = ""
                                showingAddChecklist = false
                            }
                            .font(.footnote.weight(.semibold))
                            .disabled(newChecklistTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Button("取消") {
                                newChecklistTitle = ""
                                showingAddChecklist = false
                            }
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                } else {
                    Button {
                        showingAddChecklist = true
                    } label: {
                        Label("补充待完善项", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .tactileRecessed(radius: 12)
                    }
                    .buttonStyle(.plain)
                }

                Text("用于逐步沉淀住宅档案，不设截止日期，按实际居住与测量节奏慢慢完善即可。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.muted)
            }
        }
    }

    // MARK: - Helpers

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    isSelected ? MetaSelfStyle.accent : MetaSelfStyle.surfaceRecessed,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}
