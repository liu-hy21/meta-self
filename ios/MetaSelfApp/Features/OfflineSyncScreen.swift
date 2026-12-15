import MetaSelfCore
import SwiftUI
import UIKit

struct OfflineSyncScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var downloading = false
    @State private var progress = ""
    @State private var problem: String?
    @State private var export: URL?
    @State private var exporting = false
    @State private var showingExportShare = false
    @State private var resolving: OfflineOperation?
    @State private var serverBase: String?
    @State private var confirmingResolution = false
    @State private var resolvingBusy = false
    @AppStorage("metaself.offlineMode") private var offlineMode = false

    var body: some View {
        List {
            Section("本机数据") {
                Toggle("仅使用本机数据", isOn: $offlineMode)
                    .onChange(of: offlineMode) { _, value in session.isNetworkAvailable = connectivity.isOnline && !value }
                LabeledContent("已保存的数据集", value: "\(session.offlineStatus?.responses ?? 0)")
                if let date = session.offlineStatus?.lastSync {
                    LabeledContent("上次完整下载", value: date.formatted(date: .abbreviated, time: .shortened))
                } else { Text("尚未完成首次下载").foregroundStyle(.secondary) }
                Text("文字记录保存在手机。照片、证件、体检图片和工作资产可批量下载；视频播放后保留本机文件。")
                    .font(.footnote).foregroundStyle(.secondary)
                if session.syncing { ProgressView("正在同步：" + session.syncStage) }
                if let message = session.syncMessage { Text(message).foregroundStyle(.secondary) }
                Button("立即同步", systemImage: "arrow.triangle.2.circlepath") { Task { await session.synchronize() } }
                    .disabled(session.syncing || !connectivity.isOnline || offlineMode || session.needsAuthentication)
                if session.needsAuthentication {
                    NavigationLink("重新登录以恢复同步") { LoginScreen() }
                    Text("本机数据仍可查看，待同步修改已保留。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }.metaselfRowSurface()
            Section("附件") {
                if downloading { ProgressView(progress) }
                Button("批量下载离线附件", systemImage: "arrow.down.circle") { Task { await downloadAttachments() } }
                    .disabled(downloading || session.syncing || !connectivity.isOnline || offlineMode || session.needsAuthentication)
                Text("保留已完成的下载，中断后可以重试。视频按需播放下载。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.metaselfRowSurface()
            Section("待同步修改 · \(session.offlineStatus?.pending.count ?? 0)") {
                if session.offlineStatus?.pending.isEmpty != false { Text("没有待同步修改").foregroundStyle(.secondary) }
                if session.offlineStatus?.pending.contains(where: { $0.problem != nil }) == true {
                    Button("重试全部异常项", systemImage: "arrow.clockwise") { Task { await retryAllFailed() } }
                        .disabled(session.syncing || !connectivity.isOnline || offlineMode)
                }
                ForEach(session.offlineStatus?.pending ?? []) { operation in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(title(operation.path)).font(.headline)
                            Spacer()
                            Text(operation.method)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Text("\(operation.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(operation.path)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let error = operation.problem {
                            Text(error).font(.footnote).foregroundStyle(MetaSelfStyle.hardwareRed)
                            if !IdeaAsset.isUploadPath(operation.path) && !WardrobeItem.isUploadPath(operation.path) {
                                DisclosureGroup("查看本机修改") { Text(String(decoding: operation.body, as: UTF8.self)).textSelection(.enabled) }
                                if operation.method != "POST" {
                                    Button("处理这条记录的冲突") { Task { await prepareResolution(operation) } }
                                        .disabled(resolvingBusy || !connectivity.isOnline)
                                }
                            }
                            Button("重试") { Task { await retry(operation) } }.disabled(session.syncing || !connectivity.isOnline)
                        } else {
                            HStack {
                                Text("已保存在手机，等待同步").font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                                Button("立即同步") { Task { await session.synchronize() } }
                                    .font(.footnote)
                                    .disabled(session.syncing || !connectivity.isOnline || offlineMode)
                            }
                        }
                    }.padding(.vertical, 4)
                }
            }.metaselfRowSurface()
            Section("本机副本") {
                Button {
                    Task { await prepareExport() }
                } label: {
                    HStack {
                        Label(exporting ? "正在导出本机数据…" : "导出本机数据", systemImage: "square.and.arrow.up")
                        if exporting {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(exporting)
                Text("包含本机文字数据与待同步操作。附件单独保存在本机；此文件不包含附件，也不包含登录凭据。")
                    .font(.footnote).foregroundStyle(.secondary)
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }.metaselfRowSurface()
        }
        .metaselfSurface()
        .navigationTitle("离线与同步")
        .navigationBarTitleDisplayMode(.inline)
        .task { await session.refreshOfflineStatus() }
        .sheet(isPresented: $showingExportShare) {
            if let export {
                ActivityShareSheet(items: [export])
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $confirmingResolution) {
            NavigationStack {
                List {
                    Section("本机修改") {
                        if let resolving { Text(String(decoding: resolving.body, as: UTF8.self)).textSelection(.enabled) }
                    }
                    Section("服务器当前内容") { Text(serverBase ?? "记录已不存在").textSelection(.enabled) }
                    Section {
                        Text("此操作处理这条记录的所有待同步修改。处理前会在本机保留恢复副本。")
                        Button("保留本机修改并重新同步") { Task { await resolve(keepLocal: true) } }.disabled(serverBase == nil || resolvingBusy)
                        Button("采用服务器内容", role: .destructive) { Task { await resolve(keepLocal: false) } }.disabled(resolvingBusy)
                    }
                }
                .navigationTitle("处理冲突")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("取消", systemImage: "xmark") { confirmingResolution = false } }
            }
        }
    }

    private func title(_ path: String) -> String {
        if path == FamilyGift.key { return "礼物" }
        if IdeaAsset.isUploadPath(path) { return "想法资产" }
        if WardrobeItem.isUploadPath(path) { return "衣橱" }
        if WorkAsset.isUploadPath(path) { return "工作资产" }
        if DigitalAsset.isUploadPath(path) || path.hasPrefix("/digital-assets") { return "数字资产" }
        if path.hasPrefix("/play/quotes") { return "名言与判断" }
        if path.hasPrefix("/play/places") { return "好吃又好玩" }
        if path.hasPrefix("/play/videos") { return "玩转视频" }
        if path.hasPrefix("/play") { return "玩转记录" }
        if path.hasPrefix("/mind") { return "心态记录" }
        if path.hasPrefix("/work") { return "工作记录" }
        if path.hasPrefix("/body") { return "身体记录" }
        if path.hasPrefix("/finance") { return "财商账本" }
        if path.hasPrefix("/relation") { return "亲密关系" }
        if path.hasPrefix("/family/chores") { return "家务记录" }
        if path.hasPrefix("/family/assets") { return "家庭资产" }
        if path.hasPrefix("/family/kitchen") { return "厨房记录" }
        if path.hasPrefix("/family/support") { return "客服信息" }
        return "本机修改"
    }

    private func downloadAttachments() async {
        downloading = true; problem = nil
        defer { downloading = false }
        do {
            let failed = try await session.authorized { api, token in
                try await api.downloadOfflineAttachments(token: token) { value in await MainActor.run { progress = value } }
            }
            problem = failed == 0 ? "附件下载完成" : "\(failed) 个附件尚未下载成功，已完成的文件保留在本机。可稍后重试。"
        } catch { problem = appErrorMessage(error) }
    }

    private func retry(_ operation: OfflineOperation) async {
        do { try await session.offlineStore?.retry(operation.id); await session.synchronize() }
        catch { problem = appErrorMessage(error) }
    }

    private func retryAllFailed() async {
        let failed = (session.offlineStatus?.pending ?? []).filter { $0.problem != nil }
        for operation in failed {
            try? await session.offlineStore?.retry(operation.id)
        }
        await session.synchronize()
    }

    private func prepareExport() async {
        exporting = true
        problem = nil
        defer { exporting = false }
        do {
            export = try await session.offlineStore?.exportReplica()
            if export != nil {
                showingExportShare = true
            }
        } catch {
            problem = appErrorMessage(error)
        }
    }

    private func prepareResolution(_ operation: OfflineOperation) async {
        resolvingBusy = true; defer { resolvingBusy = false }
        do {
            serverBase = try await session.authorized { try await $0.currentOfflineBase(path: operation.path, token: $1) }
            resolving = operation; confirmingResolution = true
        } catch { problem = appErrorMessage(error) }
    }

    private func resolve(keepLocal: Bool) async {
        guard let resolving else { return }
        resolvingBusy = true; defer { resolvingBusy = false }
        do {
            try await session.offlineStore?.resolve(resolving.id, serverBase: serverBase, keepLocal: keepLocal)
            confirmingResolution = false
            await session.synchronize()
        } catch { problem = appErrorMessage(error) }
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
