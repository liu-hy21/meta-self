import MetaSelfCore
import PhotosUI
import SwiftUI

@MainActor
struct BodyReimbursementsScreen: View {
    @Environment(AppSession.self) private var session
    @State private var records: [BodyReimbursement]?
    @State private var showingEditor = false
    @State private var error: String?
    @State private var revision = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if !session.isNetworkAvailable {
                    Label("离线 · 显示本机已保存的报销材料", systemImage: "wifi.slash")
                        .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error).foregroundStyle(MetaSelfStyle.secondary)
                        Button("重试") { Task { await load() } }.frame(minHeight: 44)
                    }.font(.subheadline)
                }
                if let records {
                    if records.isEmpty { emptyState }
                    ForEach(records) { record in
                        NavigationLink {
                            ReimbursementDetail(record: record)
                        } label: {
                            recordCard(record)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("body-reimbursement-record-" + record.id)
                    }
                } else if error == nil {
                    ProgressView("正在载入报销记录").frame(maxWidth: .infinity, minHeight: 180)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .metaselfSurface()
        .navigationTitle("报销")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if records?.isEmpty != true {
                    Button("新增报销", systemImage: "plus") { showingEditor = true }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("body-reimbursement-add")
                }
            }
        }
        .sheet(isPresented: $showingEditor) {
            ReimbursementEditor(onSave: save)
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await session.synchronize(); await load() }
    }

    private var emptyState: some View {
        VStack(spacing: 15) {
            Image(systemName: "folder.badge.plus")
                .font(.largeTitle.weight(.light))
                .foregroundStyle(MetaSelfStyle.info)
                .accessibilityHidden(true)
            Text("还没有报销记录").font(.headline)
            Button("新增报销", systemImage: "plus") { showingEditor = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("body-reimbursement-add")
        }
        .padding(26)
        .frame(maxWidth: .infinity)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: MetaSelfStyle.info)
    }

    private func recordCard(_ record: BodyReimbursement) -> some View {
        let breakdown = ReimbursementKind.allCases.compactMap { kind -> (ReimbursementKind, Int)? in
            let count = record.images.filter { $0.kind == kind }.count
            return count > 0 ? (kind, count) : nil
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.info)
                    .frame(width: 36, height: 36)
                    .background(MetaSelfStyle.info.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(MetaSelfStyle.info.opacity(0.28), lineWidth: 0.7)
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reimbursementDateLabel(record.day))
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                    Text("共 \(record.images.count) 张材料")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
            }
            if !breakdown.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(breakdown, id: \.0) { kind, count in
                            Text("\(kind.title) \(count)")
                                .font(.caption.monospacedDigit().weight(.medium))
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(MetaSelfStyle.background, in: Capsule())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(HomeStyle.inset + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: MetaSelfStyle.info)
        .contentShape(.rect)
    }

    private func load() async {
        let started = revision
        error = nil
        do {
            let result = try await session.authorized { api, token in
                try await api.bodyReimbursements(accessToken: token)
            }
            if !Task.isCancelled && started == revision { records = sorted(result) }
        } catch {
            if !Task.isCancelled && started == revision { self.error = appErrorMessage(error) }
        }
    }

    private func save(_ id: UUID, _ day: String, _ attachments: [ReimbursementKind: [URL]]) async throws {
        let receipt = try await session.authorized { api, token in
            try await api.uploadReimbursement(id: id, day: day, attachments: attachments, accessToken: token)
        }
        revision += 1
        records = sorted([receipt] + (records ?? []).filter { $0.id != receipt.id })
        error = nil
    }

    private func sorted(_ records: [BodyReimbursement]) -> [BodyReimbursement] {
        records.sorted {
            if $0.day != $1.day { return $0.day > $1.day }
            return $0.createdAt > $1.createdAt
        }
    }
}

@MainActor
private struct ReimbursementEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var date = Date.now
    @State private var materials: [ReimbursementKind: [ReimbursementDraftPhoto]] = [:]
    @State private var id = UUID()
    @State private var kind = ReimbursementKind.invoice
    @State private var showingPhotos = false
    @State private var selection: [PhotosPickerItem] = []
    @State private var preparing = false
    @State private var saving = false
    @State private var dateChanged = false
    @State private var discard = false
    @State private var error: String?
    let onSave: (UUID, String, [ReimbursementKind: [URL]]) async throws -> Void

    private var count: Int { materials.values.reduce(0) { $0 + $1.count } }
    private var busy: Bool { preparing || saving }
    private var dirty: Bool { dateChanged || count > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("报销日期", selection: $date, displayedComponents: .date)
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                        .accessibilityIdentifier("body-reimbursement-date")
                }.metaselfRowSurface()
                ForEach(ReimbursementKind.allCases) { category in
                    Section(category.title) {
                        ForEach(materials[category] ?? []) { draft in
                            HStack {
                                NavigationLink {
                                    PhotoPager(photos: materials[category] ?? [], initial: draft, title: { "照片 \($0.number)" }) { photo in
                                        PhotoViewer(title: "照片 \(photo.number)") { .file(photo.file.url) }
                                    }
                                } label: {
                                    Label("照片 \(draft.number)", systemImage: "photo")
                                }
                                Spacer()
                                Button("移除照片 \(draft.number)", systemImage: "xmark.circle") {
                                    materials[category]?.removeAll { $0.id == draft.id }
                                    id = UUID()
                                }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .frame(minWidth: 44, minHeight: 44)
                            }
                        }
                        Button("从相册选择", systemImage: category.symbol) {
                            kind = category
                            showingPhotos = true
                        }
                        .disabled(count >= BodyReimbursement.imageLimit)
                        .accessibilityLabel("从相册选择" + category.title)
                        .accessibilityIdentifier("body-reimbursement-picker-" + category.rawValue)
                    }.metaselfRowSurface()
                }
                if count == BodyReimbursement.imageLimit {
                    Text("每笔最多 12 张照片。").font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                }
                if let error { Text(error).foregroundStyle(MetaSelfStyle.secondary) }
                if preparing { ProgressView("正在准备照片") }
                if saving { ProgressView("正在保存报销材料") }
            }
            .metaselfSurface()
            .disabled(busy)
            .navigationTitle("新增报销")
            .navigationBarTitleDisplayMode(.inline)
            .photosPicker(isPresented: $showingPhotos, selection: $selection,
                          maxSelectionCount: max(1, BodyReimbursement.imageLimit - count),
                          selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .compatible)
            .onChange(of: selection) { _, items in
                if !items.isEmpty { Task { await prepare(items, category: kind) } }
            }
            .onChange(of: date) { _, _ in dateChanged = true; id = UUID() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if dirty { discard = true } else { dismiss() } }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(busy || count == 0)
                }
            }
            .draftDismissProtection(dirty: dirty, busy: busy, confirming: $discard) { dismiss() }
        }
    }

    private func prepare(_ items: [PhotosPickerItem], category: ReimbursementKind) async {
        guard !preparing else { return }
        preparing = true
        defer { preparing = false; selection = [] }
        error = nil
        var failed = false
        let nextNumber = (materials[category]?.map(\.number).max() ?? 0) + 1
        var imported: [ReimbursementDraftPhoto] = []
        for (index, item) in items.prefix(BodyReimbursement.imageLimit - count).enumerated() {
            do {
                guard let photo = try await item.loadTransferable(type: ImportedPhotoFile.self) else {
                    failed = true
                    continue
                }
                imported.append(ReimbursementDraftPhoto(number: nextNumber + index, file: photo))
            } catch { failed = true }
        }
        if !imported.isEmpty {
            materials[category, default: []].append(contentsOf: imported)
            id = UUID()
        }
        if failed { error = "部分照片未能读取，请重新选择。每张照片最多 25 MB。" }
    }

    private func save() async {
        guard !busy, count > 0 else { return }
        saving = true
        error = nil
        defer { saving = false }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        do {
            try await onSave(id, formatter.string(from: date), materials.mapValues { $0.map(\.file.url) })
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}

private struct ReimbursementDraftPhoto: Identifiable {
    let id = UUID()
    let number: Int
    let file: ImportedPhotoFile
}

private struct ReimbursementDetail: View {
    @Environment(\.dynamicTypeSize) private var dynamicType
    let record: BodyReimbursement

    var body: some View {
        let gallery = ReimbursementKind.allCases.flatMap { kind in record.images.filter { $0.kind == kind } }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(reimbursementDateLabel(record.day))
                    .font(.title.weight(.semibold))
                    .accessibilityIdentifier("body-reimbursement-detail-date")
                ForEach(ReimbursementKind.allCases) { kind in
                    let images = record.images.filter { $0.kind == kind }
                    if !images.isEmpty {
                        BodyDashboardCard(title: kind.title, symbol: kind.symbol) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12),
                                                    count: dynamicType.isAccessibilitySize || images.count == 1 ? 1 : 2),
                                      spacing: 12) {
                                ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
                                    NavigationLink {
                                        ReimbursementPhotoScreen(images: gallery, initial: image)
                                    } label: {
                                        ReimbursementThumbnail(image: image)
                                    }
                                    .buttonStyle(MetaSelfHomePressStyle())
                                    .accessibilityLabel("\(kind.title)照片 \(index + 1)")
                                    .accessibilityIdentifier("body-reimbursement-photo-" + image.id)
                                }
                            }
                        }
                    }
                }
            }.padding(20)
        }
        .metaselfSurface()
        .navigationTitle("报销材料")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct ReimbursementThumbnail: View {
    @Environment(AppSession.self) private var session
    @State private var preview: CGImage?
    let image: ReimbursementImage

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(MetaSelfStyle.background)
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .overlay {
                if let preview {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit().padding(5)
                } else {
                    Image(systemName: "photo").foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .task(id: session.isNetworkAvailable) {
                guard preview == nil, let url = try? await session.authorized({ api, token in
                    try await api.reimbursementImage(image, accessToken: token)
                }) else { return }
                let result = await PhotoSource.file(url).thumbnail(maxPixels: 420)
                if !Task.isCancelled { preview = result }
            }
    }
}

@MainActor
private struct ReimbursementPhotoScreen: View {
    @Environment(AppSession.self) private var session
    let images: [ReimbursementImage]
    let initial: ReimbursementImage

    var body: some View {
        PhotoPager(photos: images, initial: initial, title: photoTitle) { image in
            PhotoViewer(title: photoTitle(image), imageIdentifier: "body-reimbursement-full-photo") {
                let url = try await session.authorized { api, token in
                    try await api.reimbursementImage(image, accessToken: token)
                }
                return .file(url)
            }
        }
    }

    private func photoTitle(_ image: ReimbursementImage) -> String {
        let position = images.filter { $0.kind == image.kind }.firstIndex { $0.id == image.id } ?? 0
        return "\(image.kind.title) \(position + 1)"
    }
}

private func reimbursementDateLabel(_ day: String) -> String {
    let parts = day.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return day }
    return "\(parts[0])年\(parts[1])月\(parts[2])日"
}

private extension ReimbursementKind {
    var title: String {
        switch self {
        case .invoice: "电子发票"
        case .medicalRecord: "病历"
        case .expenseList: "费用清单"
        }
    }

    var symbol: String {
        switch self {
        case .invoice: "doc.text"
        case .medicalRecord: "cross.case"
        case .expenseList: "list.bullet.rectangle"
        }
    }
}
