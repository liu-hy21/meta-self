import LocalAuthentication
import MetaSelfCore
import Security
import SwiftUI
import UniformTypeIdentifiers

struct LoginScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var password = ""
    @State private var showPassword = false
    @State private var hasSavedPassword = false
    @State private var faceIDError: String?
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
                        HStack(spacing: 8) {
                            Group {
                                if showPassword {
                                    TextField("输入密码", text: $password)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                } else {
                                    SecureField("输入密码", text: $password)
                                }
                            }
                            .textContentType(.password)
                            .focused($passwordFocused)
                            .submitLabel(.go)
                            .onSubmit { signIn() }
                            .disabled(session.working)

                            Button {
                                showPassword.toggle()
                            } label: {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(showPassword ? "隐藏密码" : "显示密码")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(MetaSelfStyle.background,
                                    in: RoundedRectangle(cornerRadius: 18))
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
                    .buttonStyle(MetaSelfHomePressStyle())
                    .disabled(session.working || password.isEmpty)
                    .opacity(password.isEmpty ? 0.55 : 1)

                    if hasSavedPassword {
                        Button(action: signInWithFaceID) {
                            HStack(spacing: 10) {
                                Image(systemName: "faceid")
                                    .font(.title3)
                                Text("面容 ID 免密登录")
                                    .font(.headline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .background(MetaSelfStyle.background, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(MetaSelfStyle.border, lineWidth: 1)
                            }
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .disabled(session.working)
                    }

                    if let faceIDError {
                        Label(faceIDError, systemImage: "exclamationmark.circle")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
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
        .onAppear {
            hasSavedPassword = LoginPasswordKeychain.read(account: "hangyu", server: server) != nil
        }
        .onChange(of: session.needsAuthentication) { _, needed in
            if !needed { dismiss() }
        }
    }

    private func signIn() {
        guard !session.working, !password.isEmpty else { return }
        passwordFocused = false
        faceIDError = nil
        let entered = password
        Task {
            await session.signIn(server: server, email: "hangyu", password: entered)
            if session.active != nil {
                LoginPasswordKeychain.save(password: entered, account: "hangyu", server: server)
                hasSavedPassword = true
                password = ""
            }
        }
    }

    private func signInWithFaceID() {
        guard !session.working else { return }
        passwordFocused = false
        faceIDError = nil
        guard let saved = LoginPasswordKeychain.read(account: "hangyu", server: server), !saved.isEmpty else {
            hasSavedPassword = false
            faceIDError = "请先使用密码登录一次以启用面容 ID 免密登录。"
            return
        }
        let context = LAContext()
        var authError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) else {
            faceIDError = "当前设备暂不支持面容 ID，请使用密码登录。"
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "使用面容 ID 登录 MetaSelf") { success, _ in
            Task { @MainActor in
                if success {
                    await session.signIn(server: server, email: "hangyu", password: saved)
                } else {
                    faceIDError = "面容 ID 验证未通过，请重试或输入密码。"
                }
            }
        }
    }
}

private enum LoginPasswordKeychain {
    private static let service = "com.metaself.app.login-password"

    private static func key(account: String, server: String) -> String {
        "\(server)|\(account)"
    }

    static func save(password: String, account: String, server: String) {
        let acct = key(account: account, server: server)
        let data = Data(password.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: acct,
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static func read(account: String, server: String) -> String? {
        let acct = key(account: account, server: server)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: acct,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }
}

struct AccountScreen: View {
    let music: MusicPlayer
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var testingConnection = false
    @State private var connectionAlertTitle = ""
    @State private var connectionAlertMessage = ""
    @State private var showingConnectionAlert = false

    private var isOnline: Bool {
        connectivity.isOnline && session.isNetworkAvailable
    }

    private var visibleTiles: [PrivacyCard] {
        let candidates: [PrivacyCard] = [.mind, .work, .ideas, .digitalAssets, .relation]
        return candidates.filter { session.isCardVisible($0) }
    }

    var body: some View {
        let tiles = visibleTiles
        let pairCount = tiles.count / 2

        return MetaSelfHomeCanvas(title: "个人") {
            if session.isCardVisible(.body) {
                HomePortalLink(title: "身体", hint: "测量、睡眠与健康记录") {
                    BodyWorkspaceScreen()
                } label: {
                    HomeHeroCard(
                        title: "身体",
                        symbol: "waveform.path.ecg",
                        accent: MetaSelfStyle.mint,
                        height: HomeStyle.featureHeight
                    ) {
                        BodyHeroHairlineMotif()
                    }
                }
            }

            ForEach(0..<pairCount, id: \.self) { row in
                HomeAdaptiveColumns {
                    tileEntry(tiles[row * 2], asRow: false)
                } trailing: {
                    tileEntry(tiles[row * 2 + 1], asRow: false)
                }
            }

            if tiles.count.isMultiple(of: 2) == false, let last = tiles.last {
                tileEntry(last, asRow: true)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink { MusicScreen(player: music) } label: {
                    Label("音乐", systemImage: "music.note")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-music")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await testConnection() }
                } label: {
                    if testingConnection {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: isOnline ? "wifi" : "wifi.slash")
                            .foregroundStyle(isOnline ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                    }
                }
                .disabled(testingConnection)
                .accessibilityLabel(isOnline ? "在线模式，点击测试连接" : "离线模式，点击测试连接")
                .accessibilityIdentifier("home-connection-status")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        session.toggleNavigationMode()
                    }
                } label: {
                    Image(systemName: "bolt.circle")
                        .foregroundStyle(MetaSelfStyle.ink)
                }
                .accessibilityLabel("切换为注意力分类模式")
                .accessibilityIdentifier("home-attention-mode-toggle")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { AccountSettingsScreen() } label: {
                    Label("设置", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("home-settings")
            }
        }
        .alert(connectionAlertTitle, isPresented: $showingConnectionAlert) {
            if !session.isNetworkAvailable && connectivity.isOnline {
                Button("切回在线并测试") {
                    UserDefaults.standard.set(false, forKey: "metaself.offlineMode")
                    session.isNetworkAvailable = true
                    Task { await testConnection() }
                }
            } else if session.isNetworkAvailable {
                Button("切换为离线模式") {
                    UserDefaults.standard.set(true, forKey: "metaself.offlineMode")
                    session.isNetworkAvailable = false
                }
            }
            if isOnline {
                Button("立即同步") {
                    Task { await session.synchronize() }
                }
            }
            Button("好", role: .cancel) {}
        } message: {
            Text(connectionAlertMessage)
        }
    }

    private func testConnection() async {
        guard !testingConnection else { return }
        testingConnection = true
        defer { testingConnection = false }

        let serverText = session.active?.server.absoluteString ?? session.rememberedServer

        if !connectivity.isOnline {
            connectionAlertTitle = "离线模式"
            connectionAlertMessage = "当前设备无网络连接，所有离线数据与本地上传均可正常使用。"
            showingConnectionAlert = true
            return
        }

        if !session.isNetworkAvailable {
            connectionAlertTitle = "离线模式（已手动开启）"
            connectionAlertMessage = "当前处于手动离线模式，已暂停访问服务器（\(serverText)）。"
            showingConnectionAlert = true
            return
        }

        let start = Date()
        do {
            _ = try await session.authorized { api, token in
                try await api.disallowingNetwork(false).currentUser(accessToken: token)
            }
            let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
            connectionAlertTitle = "在线模式 · 连接正常"
            connectionAlertMessage = "服务器：\(serverText)\n响应延迟：\(ms) ms"
        } catch {
            connectionAlertTitle = "在线模式 · 连接失败"
            connectionAlertMessage = "服务器：\(serverText)\n原因：\(appErrorMessage(error))\n本机离线功能仍可正常使用。"
        }
        showingConnectionAlert = true
    }

    @ViewBuilder
    private func tileEntry(_ card: PrivacyCard, asRow: Bool) -> some View {
        switch card {
        case .mind:
            HomePortalLink(title: "心态", hint: "记录心结与成长感悟") {
                MindWorkspaceScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "心态", symbol: "sun.horizon", accent: MetaSelfStyle.amber, height: HomeStyle.rowHeight)
                } else {
                    HomeModuleCard(title: "心态", symbol: "sun.horizon", accent: MetaSelfStyle.amber, height: HomeStyle.tileHeight)
                }
            }
        case .work:
            HomePortalLink(title: "工作", hint: "项目、档案与工作资产") {
                WorkWorkspaceScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "工作", symbol: "briefcase", accent: MetaSelfStyle.info, height: HomeStyle.rowHeight)
                } else {
                    HomeModuleCard(title: "工作", symbol: "briefcase", accent: MetaSelfStyle.info, height: HomeStyle.tileHeight)
                }
            }
        case .ideas:
            HomePortalLink(title: "想法资产", hint: "用图片记录一个想法") {
                IdeaAssetsScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "想法资产", symbol: "photo.stack", accent: MetaSelfStyle.violet, height: HomeStyle.rowHeight)
                } else {
                    HomeModuleCard(title: "想法资产", symbol: "photo.stack", accent: MetaSelfStyle.violet, height: HomeStyle.tileHeight)
                }
            }
        case .digitalAssets:
            HomePortalLink(title: "数字资产", hint: "3D 模型、网页与各类大文件") {
                DigitalAssetsScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "数字资产", symbol: "cube.transparent", accent: MetaSelfStyle.mint, height: HomeStyle.rowHeight)
                } else {
                    HomeModuleCard(title: "数字资产", symbol: "cube.transparent", accent: MetaSelfStyle.mint, height: HomeStyle.tileHeight)
                }
            }
        case .relation:
            HomePortalLink(title: "BC", hint: "人物与相处记录") {
                RelationWorkspaceScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "BC", symbol: "person.2", accent: MetaSelfStyle.hardwareRed, height: HomeStyle.rowHeight)
                } else {
                    HomeModuleCard(title: "BC", symbol: "person.2", accent: MetaSelfStyle.hardwareRed, height: HomeStyle.tileHeight)
                }
            }
        default:
            EmptyView()
        }
    }
}

private struct BodyHeroHairlineMotif: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let mint = MetaSelfStyle.mint
            let startX = size.width * 0.36
            let endX = size.width - 18
            let span = max(1, endX - startX)
            let baseline = size.height * 0.64

            // Primary glowing waveform
            let wave1 = ecgWavePath(startX: startX, span: span, baseline: baseline, amplitude: 18)
            context.stroke(
                wave1,
                with: .color(mint.opacity(colorScheme == .dark ? 0.30 : 0.16)),
                style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
            )
            context.stroke(
                wave1,
                with: .color(mint.opacity(colorScheme == .dark ? 0.85 : 0.78)),
                style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            )

            // Secondary faint baseline echo
            let wave2 = ecgWavePath(startX: startX, span: span, baseline: baseline + 14, amplitude: 7)
            context.stroke(
                wave2,
                with: .color(MetaSelfStyle.dotMatrixOn.opacity(colorScheme == .dark ? 0.12 : 0.10)),
                style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
            )

            // Luminous pulse node at ECG peak
            let peakX = startX + span * 0.62
            let peakY = baseline - 22
            let halo = Path(ellipseIn: CGRect(x: peakX - 11, y: peakY - 11, width: 22, height: 22))
            context.fill(halo, with: .color(mint.opacity(colorScheme == .dark ? 0.32 : 0.20)))
            let core = Path(ellipseIn: CGRect(x: peakX - 3.5, y: peakY - 3.5, width: 7, height: 7))
            context.fill(core, with: .color(mint))
            let hot = Path(ellipseIn: CGRect(x: peakX - 1.5, y: peakY - 1.5, width: 3, height: 3))
            context.fill(hot, with: .color(Color.white.opacity(0.85)))
        }
    }

    private func ecgWavePath(startX: CGFloat, span: CGFloat, baseline: CGFloat, amplitude: CGFloat) -> Path {
        var path = Path()
        let samples = 64
        for i in 0...samples {
            let t = CGFloat(i) / CGFloat(samples)
            let x = startX + t * span
            // Smooth breathing sine + crisp localized heartbeat pulse at t = 0.62
            let breath = sin(t * .pi * 2.4) * (amplitude * 0.32)
            let dist = (t - 0.62) / 0.045
            let pulse = exp(-dist * dist) * (-amplitude * 1.25)
            let dipDist = (t - 0.68) / 0.035
            let dip = exp(-dipDist * dipDist) * (amplitude * 0.55)
            let y = baseline + breath + pulse + dip
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

struct AccountSettingsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var confirmingSignOut = false

    private var isOnline: Bool {
        connectivity.isOnline && session.isNetworkAvailable
    }

    private var pendingCount: Int {
        session.offlineStatus?.pending.count ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let active = session.active {
                    accountHeaderCard(active: active)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("系统与服务")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        if !session.isPresentationMode {
                            HomeAdaptiveColumns {
                                settingsCardLink(
                                    title: "模型设置",
                                    subtitle: "财商与分析参数",
                                    symbol: "cpu",
                                    accent: MetaSelfStyle.amber
                                ) {
                                    FinanceModelSettingsScreen()
                                }
                            } trailing: {
                                settingsCardLink(
                                    title: "MCP 服务",
                                    subtitle: "外部 AI 接入凭证",
                                    symbol: "point.3.connected.trianglepath.dotted",
                                    accent: MetaSelfStyle.mint
                                ) {
                                    McpSettingsScreen()
                                }
                                .accessibilityIdentifier("settings-mcp")
                            }

                            HomeAdaptiveColumns {
                                settingsCardLink(
                                    title: "隐私配置",
                                    subtitle: "已选 \(session.hiddenPrivacyCards.count) 项隐藏",
                                    symbol: "eye.slash",
                                    accent: MetaSelfStyle.violet
                                ) {
                                    PrivacySettingsScreen()
                                }
                                .accessibilityIdentifier("settings-privacy")
                            } trailing: {
                                settingsCardLink(
                                    title: "离线与同步",
                                    subtitle: pendingCount > 0 ? "\(pendingCount) 项待同步" : "本机数据已同步",
                                    subtitleAccent: pendingCount > 0 ? MetaSelfStyle.amber : nil,
                                    symbol: "arrow.triangle.2.circlepath",
                                    accent: MetaSelfStyle.info
                                ) {
                                    OfflineSyncScreen()
                                }
                            }

                            HomeAdaptiveColumns {
                                settingsCardLink(
                                    title: "注意力分级",
                                    subtitle: "\(session.highFrequencyCards.count) / \(PrivacyCard.maxHighFrequencyCount) 高频",
                                    symbol: "bolt",
                                    accent: MetaSelfStyle.amber
                                ) {
                                    AttentionHighFrequencySettingsScreen()
                                }
                                .accessibilityIdentifier("settings-attention")
                            } trailing: {
                                settingsCardLink(
                                    title: "运营中心",
                                    subtitle: "埋点与系统健康",
                                    symbol: "chart.xyaxis.line",
                                    accent: MetaSelfStyle.coral
                                ) {
                                    OpsCenterScreen()
                                }
                                .accessibilityIdentifier("settings-ops")
                            }
                        } else {
                            HomeAdaptiveColumns {
                                settingsCardLink(
                                    title: "模型设置",
                                    subtitle: "财商与分析参数",
                                    symbol: "cpu",
                                    accent: MetaSelfStyle.amber
                                ) {
                                    FinanceModelSettingsScreen()
                                }
                            } trailing: {
                                settingsCardLink(
                                    title: "离线与同步",
                                    subtitle: pendingCount > 0 ? "\(pendingCount) 项待同步" : "本机数据已同步",
                                    subtitleAccent: pendingCount > 0 ? MetaSelfStyle.amber : nil,
                                    symbol: "arrow.triangle.2.circlepath",
                                    accent: MetaSelfStyle.info
                                ) {
                                    OfflineSyncScreen()
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("账号")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        Button(role: .destructive) {
                            confirmingSignOut = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                    .font(.subheadline.weight(.semibold))
                                Text("退出登录")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                            }
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 15)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .disabled(session.working)
                        .background(
                            MetaSelfStyle.surface,
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
                        }
                    }

                    if let message = session.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(MetaSelfStyle.background)
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .task { await session.refreshOfflineStatus() }
        .confirmationDialog("退出当前账号？", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("确认退出", role: .destructive) { Task { await session.signOut() } }
            Button("取消", role: .cancel) { }
        }
    }

    private func accountHeaderCard(active: SavedSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(MetaSelfStyle.accent.opacity(0.14))
                        .frame(width: 48, height: 48)
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(MetaSelfStyle.accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text((active.account.displayName?.isEmpty == false ? active.account.displayName : nil) ?? active.account.email)
                        .font(.headline.weight(.semibold))
                    Text(active.account.email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 6) {
                    Circle()
                        .fill(isOnline ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                        .frame(width: 7, height: 7)
                    Text(isOnline ? "在线" : "离线")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isOnline ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    (isOnline ? MetaSelfStyle.mint : MetaSelfStyle.amber).opacity(0.12),
                    in: Capsule()
                )
            }

            HStack(spacing: 6) {
                Image(systemName: "server.rack")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(active.server.absoluteString)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MetaSelfStyle.background.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(16)
        .background(
            MetaSelfStyle.surface,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    private func settingsCardLink<Destination: View>(
        title: String,
        subtitle: String,
        subtitleAccent: Color? = nil,
        symbol: String,
        accent: Color,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(accent.opacity(0.14))
                            .frame(width: 38, height: 38)
                        Image(systemName: symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 4)
                }

                Spacer(minLength: 14)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(subtitleAccent ?? .secondary)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
            .background(
                ZStack(alignment: .topLeading) {
                    MetaSelfStyle.surface
                    RadialGradient(
                        colors: [accent.opacity(0.10), .clear],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: 96
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
            }
        }
        .buttonStyle(MetaSelfHomePressStyle())
    }
}

private struct PrivacySettingsScreen: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        Form {
            ForEach(PrivacyCard.Section.allCases) { section in
                Section(section.title) {
                    ForEach(PrivacyCard.cards(in: section)) { card in
                        Toggle(isOn: Binding(
                            get: { session.hiddenPrivacyCards.contains(card) },
                            set: { session.setCardHiddenInPresentationMode(card, hidden: $0) }
                        )) {
                            Label(card.title, systemImage: card.symbol)
                        }
                        .accessibilityIdentifier("privacy-card-" + card.rawValue)
                    }
                }.metaselfRowSurface()
            }

            Section {
                Button("恢复默认配置") {
                    session.resetPrivacyCardsToDefault()
                }
            } footer: {
                Text("开启的卡片将在进入展示模式后完全隐藏，且不保留占位空间。单击首页右上角图标进入展示模式；退出展示模式请长按首页标题 2 秒并验证面容 ID。")
            }.metaselfRowSurface()
        }
        .metaselfSurface()
        .navigationTitle("隐私配置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct McpSettingsScreen: View {
    @Environment(AppSession.self) private var session
    @State private var status: McpTokenStatus?
    @State private var ttlDays = 3
    @State private var loading = false
    @State private var working = false
    @State private var copied = false
    @State private var error: String?

    private let ttlOptions = [1, 3, 7]

    private var endpointURL: String {
        let base = (session.active?.server.absoluteString ?? session.rememberedServer)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(base)/api/mcp"
    }

    private var configJSON: String? {
        guard let status, status.isActive, let token = status.token else { return nil }
        return """
        {
          "mcpServers": {
            "metaself": {
              "url": "\(endpointURL)",
              "headers": {
                "Authorization": "Bearer \(token)"
              }
            }
          }
        }
        """
    }

    private var remainingText: String {
        guard let status else { return "" }
        if status.isActive {
            let secs = status.remainingSeconds
            let days = secs / 86400
            let hours = (secs % 86400) / 3600
            if days > 0 {
                return "剩余 \(days) 天 \(hours) 小时"
            }
            let mins = max(1, (secs % 3600) / 60)
            return hours > 0 ? "剩余 \(hours) 小时 \(mins) 分钟" : "剩余 \(mins) 分钟"
        }
        if status.isExpired { return "密钥已过期，外部调用已自动拦截" }
        return "尚未生成限时 MCP 密钥"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: HomeStyle.gap) {
                // Status Card
                TactileCard(
                    radius: HomeStyle.canvasRadius,
                    padding: HomeStyle.inset + 2,
                    spacing: 12
                ) {
                    HStack {
                        Label("MCP 接入状态", systemImage: "point.3.connected.trianglepath.dotted")
                            .font(.headline)
                            .foregroundStyle(MetaSelfStyle.ink)
                        Spacer()
                        statusBadge
                    }

                    if loading && status == nil {
                        ProgressView("正在读取状态")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    } else {
                        Text(remainingText)
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                        if let expiresAt = status?.expiresAt {
                            LabeledContent("到期时间") {
                                Text(expiresAt, format: .dateTime.year().month().day().hour().minute())
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            .font(.footnote)
                        }
                        LabeledContent("服务地址") {
                            Text(endpointURL)
                                .font(.caption.monospaced())
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .font(.footnote)
                    }
                }

                // Generator Card
                TactileCard(radius: HomeStyle.canvasRadius, padding: HomeStyle.inset + 2, spacing: 14) {
                    Text("有效期")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)

                    TactileSlidingTabs(
                        options: ttlOptions,
                        selection: ttlDays,
                        title: { "\($0) 天" }
                    ) { ttlDays = $0 }

                    Button {
                        Task { await generate() }
                    } label: {
                        HStack(spacing: 8) {
                            if working {
                                ProgressView().tint(MetaSelfStyle.onAccent)
                            } else {
                                Image(systemName: "key.fill")
                            }
                            Text(status?.isActive == true ? "重新生成（\(ttlDays) 天有效）" : "生成 MCP 配置（\(ttlDays) 天有效）")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .disabled(working)
                    .accessibilityIdentifier("mcp-generate-button")

                    if status?.isActive == true {
                        Button(role: .destructive) {
                            Task { await revoke() }
                        } label: {
                            Text("立即停用当前密钥")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.hardwareRed)
                                .frame(maxWidth: .infinity, minHeight: 36)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .disabled(working)
                    }

                    if let error {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                }

                // JSON Output Card
                if let json = configJSON {
                    TactileCard(radius: HomeStyle.canvasRadius, padding: HomeStyle.inset + 2, spacing: 12) {
                        HStack {
                            Text("MCP 配置 JSON")
                                .font(.headline)
                                .foregroundStyle(MetaSelfStyle.ink)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = json
                                copied = true
                                Task {
                                    try? await Task.sleep(for: .seconds(1.6))
                                    copied = false
                                }
                            } label: {
                                Label(copied ? "已复制" : "复制 JSON", systemImage: copied ? "checkmark" : "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.mint)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                        }

                        Text(json)
                            .font(.caption.monospaced())
                            .foregroundStyle(MetaSelfStyle.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .tactileRecessed(radius: 12)
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .metaselfSurface()
        .navigationTitle("MCP 服务")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private var statusBadge: some View {
        let isActive = status?.isActive == true
        let isExpired = status?.isExpired == true
        let title = isActive ? "生效中" : (isExpired ? "已过期" : "未生成")
        let tint = isActive ? MetaSelfStyle.mint : (isExpired ? MetaSelfStyle.hardwareRed : MetaSelfStyle.secondary)
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(tint.opacity(0.14), in: Capsule())
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            status = try await session.authorized { api, token in
                try await api.mcpTokenStatus(accessToken: token)
            }
        } catch {
            self.error = appErrorMessage(error)
        }
    }

    private func generate() async {
        guard !working else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            status = try await session.authorized { api, token in
                try await api.generateMcpToken(ttlDays: ttlDays, accessToken: token)
            }
        } catch {
            self.error = appErrorMessage(error)
        }
    }

    private func revoke() async {
        guard !working else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            status = try await session.authorized { api, token in
                try await api.revokeMcpToken(accessToken: token)
            }
        } catch {
            self.error = appErrorMessage(error)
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
