import SwiftUI
import UniformTypeIdentifiers

struct LoginScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var password = ""
    @FocusState private var passwordFocused: Bool

    private var server: String {
        Bundle.main.object(forInfoDictionaryKey: "MetaSelfServerURL") as? String ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                VStack(alignment: .leading, spacing: 18) {
                    Image("BrandLogo")
                        .resizable().scaledToFit()
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .accessibilityHidden(true)
                    Text("MetaSelf").font(.largeTitle.weight(.bold))
                    Text("让生活，回到自己手中。")
                        .font(.title3).foregroundStyle(.secondary)
                }
                .padding(.top, 36)

                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("你的账号").font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.fill").font(.title2)
                                .foregroundStyle(MetaSelfStyle.accent)
                            Text("hangyu").font(.title2.weight(.semibold))
                            Spacer()
                            Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("密码").font(.subheadline.weight(.medium))
                        SecureField("输入密码", text: $password)
                            .textContentType(.password)
                            .focused($passwordFocused)
                            .submitLabel(.go)
                            .onSubmit { signIn() }
                            .padding(16)
                            .background(MetaSelfStyle.background,
                                        in: RoundedRectangle(cornerRadius: 18))
                            .disabled(session.working)
                    }
                    Button(action: signIn) {
                        HStack(spacing: 12) {
                            if session.working { ProgressView().tint(MetaSelfStyle.onAccent) }
                            Text(session.working ? "正在登录…" : "登录").font(.headline)
                            if !session.working { Image(systemName: "arrow.right") }
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .background(MetaSelfStyle.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(session.working || password.isEmpty)
                    .opacity(password.isEmpty ? 0.55 : 1)
                    if session.restoreFailed {
                        Button("重试恢复会话") { session.loadFromVault() }
                            .disabled(session.working)
                    }
                    if let message = session.message {
                        Label(message, systemImage: "exclamationmark.circle")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .accessibilityIdentifier("login-status")
                    }
                }
                .padding(26)
                .background(MetaSelfStyle.surface,
                            in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(MetaSelfStyle.background)
        .tint(MetaSelfStyle.accent)
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: session.needsAuthentication) { _, needed in
            if !needed { dismiss() }
        }
    }

    private func signIn() {
        guard !session.working, !password.isEmpty else { return }
        passwordFocused = false
        Task {
            await session.signIn(server: server, email: "hangyu", password: password)
            if session.active != nil { password = "" }
        }
    }
}

struct AccountScreen: View {

    var body: some View {
        MetaSelfHomeScreen(title: "个人") {
            MetaSelfHomeEntry(title: "身体", symbol: "heart.text.square", hint: "测量、睡眠与健康记录", prominence: .featured) {
                BodyWorkspaceScreen()
            }
            MetaSelfHomePair {
                MetaSelfHomeEntry(title: "心态", symbol: "book.closed", hint: "记录情绪与心理状态") {
                    MindWorkspaceScreen()
                }
                MetaSelfHomeEntry(title: "工作", symbol: "briefcase", hint: "工作日志、档案与证件") {
                    WorkWorkspaceScreen()
                }
            }
            MetaSelfHomeEntry(title: "BC", symbol: "person.2", hint: "人物与相处记录", prominence: .compact) {
                RelationWorkspaceScreen()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { AccountSettingsScreen() } label: {
                    Label("设置", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-settings")
            }
        }
    }
}

private struct AccountSettingsScreen: View {
    @Environment(AppSession.self) private var session
    @State private var confirmingSignOut = false

    var body: some View {
        Form {
            if let active = session.active {
                Section("账号") {
                    if let name = active.account.displayName, !name.isEmpty { Text(name) }
                    Text(active.account.email)
                    Text(active.server.absoluteString)
                        .foregroundStyle(.secondary)
                    NavigationLink("模型设置") { FinanceModelSettingsScreen(showsPrivateViewControl: true) }
                    NavigationLink("离线与同步") { OfflineSyncScreen() }
                    AccountContextExport()
                    Button("退出登录", role: .destructive) {
                        confirmingSignOut = true
                    }
                    .frame(minHeight: 44)
                    .disabled(session.working)
                    if let message = session.message {
                        Text(message).foregroundStyle(.secondary)
                    }
                }.metaselfRowSurface()
            }
        }.metaselfSurface()
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("退出当前账号？", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("确认退出", role: .destructive) { Task { await session.signOut() } }
            Button("取消", role: .cancel) { }
        }
    }
}

private struct AccountContextExport: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var exporting = false
    @State private var fetching = false
    @State private var document: ContextDocument?
    @State private var problem: String?

    var body: some View {
        Button(fetching ? "正在生成…" : "导出上下文", systemImage: "square.and.arrow.up") {
            Task { await prepare() }
        }
        .disabled(fetching || exporting || !connectivity.isOnline)
        .fileExporter(
            isPresented: $exporting, document: document, contentType: ContextDocument.type,
            defaultFilename: "metaself-context-\(Date.now.ISO8601Format().prefix(10)).md"
        ) { result in
            document = nil
            if case .failure(let error) = result { problem = appErrorMessage(error) }
        }
        .onChange(of: exporting) { _, active in
            if !active { document = nil }
        }
        .alert("无法导出", isPresented: Binding(
            get: { problem != nil }, set: { if !$0 { problem = nil } }
        )) {
            Button("好", role: .cancel) { problem = nil }
        } message: {
            Text(problem ?? "")
        }
    }

    @MainActor
    private func prepare() async {
        guard !fetching, let sessionID = session.sessionID else { return }
        fetching = true
        defer { fetching = false }
        do {
            let data = try await session.authorized { try await $0.exportContext(accessToken: $1) }
            guard sessionID == session.sessionID else { return }
            document = ContextDocument(data: data)
            exporting = true
        } catch {
            problem = appErrorMessage(error)
        }
    }
}

private struct ContextDocument: FileDocument {
    static let type = UTType(filenameExtension: "md") ?? .plainText
    static var readableContentTypes: [UTType] { [type] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// Shared by personal editors: a cancelled sheet must not silently drop a draft.
extension View {
    func draftDismissProtection(dirty: Bool, busy: Bool, confirming: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        interactiveDismissDisabled(busy || dirty)
            .confirmationDialog("放弃未保存的内容？", isPresented: confirming, titleVisibility: .visible) {
                Button("放弃更改", role: .destructive, action: discard)
                Button("继续编辑", role: .cancel) { }
            }
    }
}
