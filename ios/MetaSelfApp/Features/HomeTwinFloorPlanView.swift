import PhotosUI
import SwiftUI

// MARK: - Interactive 2D Floor Plan Canvas

struct HomeFloorPlanCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    let store: HomeTwinStore
    let layer: FloorPlanLayer
    let version: FloorPlanVersion
    var selectedRoomID: String? = nil
    var selectedAssetID: String? = nil
    let onSelectRoom: (String) -> Void
    let onSelectAsset: (String) -> Void

    private var customImage: UIImage? {
        switch version {
        case .calibrated: store.loadImage(named: store.archive.floorPlan.calibratedImageFilename)
        case .original: store.loadImage(named: store.archive.floorPlan.originalImageFilename)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // Architectural drafting board background
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colorScheme == .dark ? Color(red: 0.09, green: 0.09, blue: 0.11) : Color(red: 0.97, green: 0.96, blue: 0.94))

                if let customImage {
                    Image(uiImage: customImage)
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    vectorFloorPlan(in: size)
                }

                // Subtle compass / north mark
                VStack {
                    HStack {
                        Spacer()
                        HStack(spacing: 3) {
                            Image(systemName: "location.north.fill")
                                .font(.system(size: 8, weight: .bold))
                            Text("N")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(MetaSelfStyle.surface.opacity(0.85), in: Capsule())
                    }
                    Spacer()
                }
                .padding(10)
                .allowsHitTesting(false)
            }
        }
        .aspectRatio(1.4, contentMode: .fit)
    }

    private func vectorFloorPlan(in size: CGSize) -> some View {
        let inset: CGFloat = 14
        let planW = max(1, size.width - inset * 2)
        let planH = max(1, size.height - inset * 2)

        return ZStack(alignment: .topLeading) {
            // Subtle drafting grid
            Canvas { context, canvasSize in
                let step: CGFloat = 18
                var grid = Path()
                var x: CGFloat = 0
                while x <= canvasSize.width {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: canvasSize.height))
                    x += step
                }
                var y: CGFloat = 0
                while y <= canvasSize.height {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: canvasSize.width, y: y))
                    y += step
                }
                context.stroke(
                    grid,
                    with: .color(colorScheme == .dark ? Color.white.opacity(0.035) : Color.black.opacity(0.035)),
                    lineWidth: 0.5
                )

                // Outer architectural perimeter shadow/slab
                let outer = CGRect(
                    x: inset + 0.04 * planW,
                    y: inset + 0.04 * planH,
                    width: 0.92 * planW,
                    height: 0.90 * planH
                )
                context.stroke(
                    Path(outer),
                    with: .color(wallColor.opacity(version == .original ? 0.55 : 0.92)),
                    style: StrokeStyle(
                        lineWidth: version == .original ? 1.8 : 2.6,
                        dash: version == .original ? [5, 3] : []
                    )
                )

                // Draw doors & windows per room
                for room in store.archive.rooms {
                    let rect = CGRect(
                        x: inset + room.floorRect.x * planW,
                        y: inset + room.floorRect.y * planH,
                        width: room.floorRect.width * planW,
                        height: room.floorRect.height * planH
                    )
                    for opening in room.openings {
                        drawOpening(opening, in: rect, context: &context)
                    }
                }
            }
            .allowsHitTesting(false)

            // Interactive room polygons
            ForEach(store.archive.rooms) { room in
                let rect = CGRect(
                    x: inset + room.floorRect.x * planW,
                    y: inset + room.floorRect.y * planH,
                    width: room.floorRect.width * planW,
                    height: room.floorRect.height * planH
                )
                let isSelected = selectedRoomID == room.id

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onSelectRoom(room.id)
                } label: {
                    ZStack {
                        Rectangle()
                            .fill(roomFill(for: room, isSelected: isSelected))
                            .overlay {
                                Rectangle()
                                    .strokeBorder(
                                        isSelected ? MetaSelfStyle.coral : wallColor.opacity(0.72),
                                        style: StrokeStyle(
                                            lineWidth: isSelected ? 2 : (version == .original ? 1.1 : 1.5),
                                            dash: version == .original ? [4, 3] : []
                                        )
                                    )
                            }

                        VStack(alignment: layer == .furniture ? .leading : .center, spacing: 1.5) {
                            Text(room.name)
                                .font(.system(size: rect.width < 60 ? 8.5 : (layer == .furniture ? 9.5 : 11), weight: .semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)

                            if layer == .architectural && rect.height > 44 {
                                Text(room.areaState == .pending ? "待实测" : room.areaText)
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(1)
                            } else if layer == .zoning && rect.height > 44 {
                                Text(room.zone.title)
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(room.zone.tint)
                                    .lineLimit(1)
                            }
                        }
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity,
                            alignment: layer == .furniture ? .topLeading : .center
                        )
                        .padding(layer == .furniture ? 4 : 2)
                        .opacity(layer == .furniture ? 0.65 : 1.0)
                    }
                }
                .buttonStyle(.plain)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .accessibilityLabel("房间 \(room.name)")
                .accessibilityIdentifier("floorplan-room-\(room.id)")
            }

            // Interactive furniture layer (tapping opens the EXACT same HomeAsset sheet)
            if layer == .furniture {
                ForEach(store.archive.assets) { asset in
                    if let p = asset.placement {
                        let w = max(14, p.width * planW)
                        let h = max(10, p.depth * planH)
                        let cx = inset + p.x * planW
                        let cy = inset + p.y * planH
                        let isSelected = selectedAssetID == asset.id

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSelectAsset(asset.id)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: p.meshKind == .diningTable || p.meshKind == .coffeeTable || p.meshKind == .sofa ? 6 : 2.5, style: .continuous)
                                    .fill(Color(homeHex: p.hexColor).opacity(colorScheme == .dark ? 0.88 : 0.92))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: p.meshKind == .diningTable || p.meshKind == .coffeeTable || p.meshKind == .sofa ? 6 : 2.5, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? MetaSelfStyle.coral : Color.black.opacity(colorScheme == .dark ? 0.45 : 0.28),
                                                lineWidth: isSelected ? 2 : 0.9
                                            )
                                    }
                                if w >= 34 && h >= 18 {
                                    Text(asset.name)
                                        .font(.system(size: 7.5, weight: .semibold))
                                        .foregroundStyle(p.hexColor.uppercased() == "#292929" ? Color.white : Color(red: 0.14, green: 0.12, blue: 0.11))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .padding(.horizontal, 2)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(width: w, height: h)
                        .position(x: cx, y: cy)
                        .accessibilityLabel("家具 \(asset.name)")
                        .accessibilityIdentifier("floorplan-asset-\(asset.id)")
                    }
                }
            }
        }
    }

    private var wallColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.62) : Color(red: 0.22, green: 0.20, blue: 0.18)
    }

    private func roomFill(for room: HomeRoom, isSelected: Bool) -> Color {
        if isSelected {
            return MetaSelfStyle.coral.opacity(colorScheme == .dark ? 0.24 : 0.16)
        }
        switch layer {
        case .zoning:
            return room.zone.tint.opacity(colorScheme == .dark ? 0.26 : 0.22)
        case .architectural, .furniture:
            switch room.zone {
            case .social:
                return colorScheme == .dark ? Color(red: 0.17, green: 0.16, blue: 0.15) : Color(red: 0.94, green: 0.92, blue: 0.88)
            case .privateSpace:
                return colorScheme == .dark ? Color(red: 0.14, green: 0.14, blue: 0.16) : Color(red: 0.92, green: 0.91, blue: 0.89)
            case .utility:
                return colorScheme == .dark ? Color(red: 0.13, green: 0.13, blue: 0.14) : Color(red: 0.89, green: 0.88, blue: 0.85)
            }
        }
    }

    private func drawOpening(_ opening: FloorOpening, in rect: CGRect, context: inout GraphicsContext) {
        let start: CGPoint
        let end: CGPoint
        switch opening.edge {
        case .top:
            start = CGPoint(x: rect.minX + rect.width * opening.offset, y: rect.minY)
            end = CGPoint(x: rect.minX + rect.width * (opening.offset + opening.span), y: rect.minY)
        case .bottom:
            start = CGPoint(x: rect.minX + rect.width * opening.offset, y: rect.maxY)
            end = CGPoint(x: rect.minX + rect.width * (opening.offset + opening.span), y: rect.maxY)
        case .left:
            start = CGPoint(x: rect.minX, y: rect.minY + rect.height * opening.offset)
            end = CGPoint(x: rect.minX, y: rect.minY + rect.height * (opening.offset + opening.span))
        case .right:
            start = CGPoint(x: rect.maxX, y: rect.minY + rect.height * opening.offset)
            end = CGPoint(x: rect.maxX, y: rect.minY + rect.height * (opening.offset + opening.span))
        }

        var path = Path()
        path.move(to: start)
        path.addLine(to: end)

        if opening.isWindow {
            context.stroke(path, with: .color(MetaSelfStyle.mint.opacity(0.9)), lineWidth: 3.2)
        } else {
            context.stroke(path, with: .color(MetaSelfStyle.coral.opacity(0.75)), lineWidth: 2.2)
        }
    }
}

// MARK: - Space Tab Floor Plan Card

struct HomeFloorPlanCard: View {
    let store: HomeTwinStore
    @Binding var layer: FloorPlanLayer
    @Binding var version: FloorPlanVersion
    let onOpenFullScreen: () -> Void
    let onSelectRoom: (String) -> Void
    let onSelectAsset: (String) -> Void

    var body: some View {
        TactileCard(padding: 16, spacing: 12, ambientGlow: MetaSelfStyle.coral, isElevated: true) {
            TactileSectionHeader(title: "建筑平面图", symbol: "map", tint: MetaSelfStyle.coral) {
                Button {
                    onOpenFullScreen()
                } label: {
                    HStack(spacing: 4) {
                        Text("查看全图")
                            .font(.footnote.weight(.medium))
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .tactileRecessed(radius: 12)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-floorplan-fullscreen")
            }

            // Three observation layers
            TactileSlidingTabs(
                options: FloorPlanLayer.allCases,
                selection: layer,
                title: \.title,
                dotColor: { _ in MetaSelfStyle.coral },
                identifier: { "floorplan-layer-\($0.rawValue)" },
                compact: true
            ) { selected in
                layer = selected
            }

            HomeFloorPlanCanvas(
                store: store,
                layer: layer,
                version: version,
                onSelectRoom: onSelectRoom,
                onSelectAsset: onSelectAsset
            )

            // Zoning legend when in zoning mode
            if layer == .zoning {
                HStack(spacing: 14) {
                    ForEach(RoomZone.allCases) { zone in
                        HStack(spacing: 5) {
                            Circle().fill(zone.tint).frame(width: 8, height: 8)
                            Text(zone.title)
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    Spacer()
                }
            }

            // Calibration & version status footer
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(store.archive.floorPlan.isCalibrated ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                        .frame(width: 6, height: 6)
                    Text(store.archive.floorPlan.isCalibrated ? "已实测校正" : "户型图 · 尺寸与结构待校正")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                Spacer()
                Menu {
                    ForEach(FloorPlanVersion.allCases) { item in
                        Button {
                            version = item
                        } label: {
                            if version == item {
                                Label(item.title, systemImage: "checkmark")
                            } else {
                                Text(item.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(version.title)
                            .font(.caption.weight(.medium))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .tactileRecessed(radius: 10)
                }
            }

            Text(layer == .furniture ? "点击平面中的房间或家具，直接查看对应档案。" : "点击任意房间查看空间档案，原始图与校正版同步保留。")
                .font(.caption)
                .foregroundStyle(MetaSelfStyle.muted)
        }
    }
}

// MARK: - Full Screen Interactive Floor Plan Viewer + Offline Image Import

struct HomeFloorPlanFullScreenView: View {
    @Environment(\.dismiss) private var dismiss
    let store: HomeTwinStore
    @Binding var layer: FloorPlanLayer
    @Binding var version: FloorPlanVersion
    let onSelectRoom: (String) -> Void
    let onSelectAsset: (String) -> Void

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var pickedPhotoItem: PhotosPickerItem?
    @State private var importTargetVersion: FloorPlanVersion = .calibrated

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    TactileSlidingTabs(
                        options: FloorPlanLayer.allCases,
                        selection: layer,
                        title: \.title,
                        dotColor: { _ in MetaSelfStyle.coral },
                        compact: true
                    ) { layer = $0 }
                }
                .padding(.horizontal, HomeStyle.gutter)

                HStack(spacing: 8) {
                    ForEach(FloorPlanVersion.allCases) { item in
                        Button {
                            version = item
                        } label: {
                            Text(item.title)
                                .font(.caption.weight(version == item ? .semibold : .medium))
                                .foregroundStyle(version == item ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    version == item ? MetaSelfStyle.accent : MetaSelfStyle.surfaceRecessed,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            scale = 1
                            lastScale = 1
                            offset = .zero
                            lastOffset = .zero
                        }
                    } label: {
                        Label("复位", systemImage: "arrow.counterclockwise")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, HomeStyle.gutter)

                // Zoomable & pannable interactive canvas
                GeometryReader { _ in
                    HomeFloorPlanCanvas(
                        store: store,
                        layer: layer,
                        version: version,
                        onSelectRoom: { id in
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onSelectRoom(id)
                            }
                        },
                        onSelectAsset: { id in
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onSelectAsset(id)
                            }
                        }
                    )
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = min(max(1.0, lastScale * value), 3.2)
                            }
                            .onEnded { _ in
                                lastScale = scale
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                guard scale > 1.01 else { return }
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 12)

                // Calibration & Offline Import Bar
                TactileCard(padding: 14, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.archive.floorPlan.isCalibrated ? "当前状态：已完成实测校正" : "当前状态：待实测校正")
                                .font(.subheadline.weight(.semibold))
                            Text(store.archive.floorPlan.calibrationNote)
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Spacer()
                        Button(store.archive.floorPlan.isCalibrated ? "标记待校" : "标记已校") {
                            store.toggleFloorPlanCalibrated()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .tactileRecessed(radius: 10)
                    }

                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                            Label("导入\(version.title)图片", systemImage: "photo.badge.plus")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .tactileRecessed(radius: 12)
                        }
                        .onChange(of: version) { _, newValue in
                            importTargetVersion = newValue
                        }

                        let hasImage = (version == .calibrated && store.archive.floorPlan.calibratedImageFilename != nil)
                            || (version == .original && store.archive.floorPlan.originalImageFilename != nil)
                        if hasImage {
                            Button(role: .destructive) {
                                store.clearFloorPlanImage(version: version)
                            } label: {
                                Text("切回矢量图")
                                    .font(.footnote.weight(.medium))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 38)
                                    .tactileRecessed(radius: 12)
                            }
                        }
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.bottom, 12)
            }
            .padding(.top, 8)
            .metaselfSurface()
            .navigationTitle("建筑平面图")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear { importTargetVersion = version }
            .onChange(of: pickedPhotoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        store.setFloorPlanImage(data, version: importTargetVersion)
                    }
                    pickedPhotoItem = nil
                }
            }
        }
    }
}
