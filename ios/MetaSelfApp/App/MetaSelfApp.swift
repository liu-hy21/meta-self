import AVFoundation
import SwiftData
import SwiftUI
import UserNotifications

@main @MainActor
struct MetaSelfApp: App {
    @State private var session = AppSession()
    @State private var connectivity = Connectivity()
    private let cache = try? ModelContainer(for: CachedPlanWorkspace.self)

    init() {
        UNUserNotificationCenter.current().delegate = InboxNotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let cache {
                    root.modelContainer(cache)
                } else {
                    ContentUnavailableView("无法打开本机数据", systemImage: "externaldrive.badge.exclamationmark")
                }
            }
            .environment(session)
            .environment(connectivity)
            .tint(MetaSelfStyle.accent)
            #if TODAY_CHECKS && targetEnvironment(simulator)
            .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-today-dark") ? .dark : nil)
            .dynamicTypeSize((ProcessInfo.processInfo.arguments.contains("-today-large") ? DynamicTypeSize.accessibility1 : .xSmall)...)
            #endif
        }
    }

    private var root: some View {
        Group {
            if !session.restored {
                ProgressView("正在恢复会话")
            } else if let active = session.active {
                HomeTabs(scope: active.scope).id(active.scope)
            } else {
                NavigationStack { LoginScreen() }
            }
        }
        .task { await session.restore() }
    }
}

private struct HomeTabs: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("metaself.offlineMode") private var offlineMode = false
    @State private var selectedTab = 5
    @State private var openedInboxItem: InboxItem?
    @State private var music: MusicPlayer
    let scope: String

    init(scope: String) {
        self.scope = scope
        _music = State(initialValue: MusicPlayer(scope: scope))
    }

    private func openInboxRoute() {
        guard let item = InboxScheduler.shared.takeRoute(scope: scope, presentationMode: session.isPresentationMode) else { return }
        if session.navigationMode == .attention { selectedTab = 6 }
        openedInboxItem = item
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            if session.navigationMode == .attention {
                NavigationStack { TodayScreen(scope: scope) }
                    .tag(5)
                    .tabItem { Label("今天", systemImage: "sun.horizon") }
                NavigationStack { InboxScreen(scope: scope) }
                    .tag(6)
                    .tabItem { Label("Dots", image: "DotsTabIcon") }
                NavigationStack { AttentionHubScreen(scope: scope) }
                    .tag(10)
                    .tabItem { Label("高频", systemImage: "bolt") }
            } else {
                NavigationStack { FamilyScreen(scope: scope) }
                    .tag(1)
                    .tabItem { Label("家庭", systemImage: "house") }
                NavigationStack { PlayHubScreen() }
                    .tag(2)
                    .tabItem { Label("玩转", systemImage: "map") }
                NavigationStack { AccountScreen(music: music) }
                    .tag(3)
                    .tabItem { Label("个人", systemImage: "person.crop.circle") }
            }
        }
        .tint(MetaSelfStyle.accent)
        .onAppear {
            if session.navigationMode == .domain && [5, 6, 10].contains(selectedTab) {
                selectedTab = 1
            } else if session.navigationMode == .attention && [1, 2, 3].contains(selectedTab) {
                selectedTab = 5
            }
            let telemetry = TelemetryStore.shared(for: scope)
            telemetry.track(category: "lifecycle", name: "app.launch", module: "app")
            telemetry.markForeground()
            openInboxRoute()
        }
        .onChange(of: selectedTab) { _, tab in
            let tabName: String = switch tab {
            case 5: "今天"
            case 6: "Dots"
            case 10: "高频"
            case 1: "家庭"
            case 2: "玩转"
            case 3: "个人"
            default: "tab-\(tab)"
            }
            TelemetryStore.shared(for: scope).track(category: "navigation", name: "tab.switch", module: tabName)
        }
        .onChange(of: session.navigationMode) { _, mode in
            TelemetryStore.shared(for: scope).track(
                category: "action",
                name: "mode.navigation_switch",
                module: "app",
                props: ["mode": mode == .attention ? "attention" : "domain"]
            )
            if mode == .attention && [1, 2, 3].contains(selectedTab) {
                selectedTab = 10
            } else if mode == .domain && [5, 6, 10].contains(selectedTab) {
                selectedTab = 3
            }
        }
        .onChange(of: session.isPresentationMode) { _, on in
            if on, openedInboxItem?.isPrivate == true { openedInboxItem = nil }
            Task { await InboxScheduler.shared.refresh(scope: scope, session: session) }
            TelemetryStore.shared(for: scope).track(
                category: "action",
                name: "mode.presentation_switch",
                module: "app",
                props: ["enabled": on ? "true" : "false"]
            )
        }
        .task(id: connectivity.isOnline && !offlineMode) {
            let online = connectivity.isOnline && !offlineMode
            session.isNetworkAvailable = online
            let telemetry = TelemetryStore.shared(for: scope)
            telemetry.track(category: "network", name: "network.status_change", module: "sync", props: ["online": online ? "true" : "false"])
            await session.refreshOfflineStatus()
            if online {
                await session.synchronize()
                await DotsStore.shared(for: scope).sync(session: session)
                await telemetry.flush(session: session)
                await WorkDailyLogStore.shared(for: scope).sync(session: session)
                await LocalDocumentsSync.syncAll(scope: scope, session: session)
            }
            await InboxScheduler.shared.refresh(scope: scope, session: session)
        }
        .onChange(of: InboxScheduler.shared.route) { _, _ in openInboxRoute() }
        .onReceive(NotificationCenter.default.publisher(for: .metaselfOpenDotsTab)) { _ in
            if session.navigationMode == .attention {
                selectedTab = 6
            }
        }
        .sheet(item: $openedInboxItem) { item in
            NavigationStack {
                InboxDetail(item: item)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("完成") { openedInboxItem = nil } }
                    }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            let telemetry = TelemetryStore.shared(for: scope)
            if phase == .active {
                telemetry.markForeground()
                if session.isNetworkAvailable {
                    Task {
                        await session.synchronize()
                        await DotsStore.shared(for: scope).sync(session: session)
                        await telemetry.flush(session: session)
                        await WorkDailyLogStore.shared(for: scope).sync(session: session)
                        await LocalDocumentsSync.syncAll(scope: scope, session: session)
                    }
                }
                Task { await InboxScheduler.shared.refresh(scope: scope, session: session) }
            } else if phase == .background {
                telemetry.markBackground()
                if session.isNetworkAvailable {
                    Task {
                        await WorkDailyLogStore.shared(for: scope).sync(session: session)
                        await LocalDocumentsSync.syncAll(scope: scope, session: session)
                    }
                }
            }
        }
        .task { await music.loadLibrary() }
        .onDisappear { music.close() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                music.interrupt()
            } else {
                let options = AVAudioSession.InterruptionOptions(
                    rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                )
                music.endInterruption(shouldResume: options.contains(.shouldResume))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
            if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                music.pause()
            }
        }
    }
}

// One app-wide TactileGlassUI visual system (OLED Tactile Glass Dark + Alabaster Hardware Light).
enum MetaSelfStyle {
    // Surface ladder
    static let background = adaptive(0xF3F3F5, 0x000000)
    static let surface = adaptive(0xFFFFFF, 0x121215)
    static let surfaceElevated = adaptive(0xFFFFFF, 0x1C1C21)
    static let surfaceRecessed = adaptive(0xE5E5E9, 0x0C0C0F)
    static let featuredSurface = adaptive(0xFFFFFF, 0x16161B)

    // Ink hierarchy
    static let ink = adaptiveAlpha(0x111114, 0.94, 0xFFFFFF, 0.94)
    static let secondary = adaptiveAlpha(0x111114, 0.54, 0xFFFFFF, 0.56)
    static let muted = adaptiveAlpha(0x111114, 0.34, 0xFFFFFF, 0.34)

    // Brand & restrained semantic accents (Titanium monochrome chrome, zero green UI)
    static let accent = adaptive(0x18181B, 0xF4F4F6)
    static let highlight = adaptive(0xEAEAEF, 0x24242B)
    static let onAccent = adaptive(0xFFFFFF, 0x0A0A0D)
    static let selection = adaptiveAlpha(0x111114, 0.08, 0xFFFFFF, 0.10)
    static let border = adaptiveAlpha(0x000000, 0.08, 0xFFFFFF, 0.10)

    // Tactile module glow & hardware accents (budgeted per screen, zero green)
    static let amber = adaptive(0xD97706, 0xF59E0B)
    static let coral = adaptive(0xEA580C, 0xFB923C)
    static let info = adaptive(0x3B82F6, 0x60A5FA)
    static let mint = adaptive(0x0284C7, 0x38BDF8)      // Glacial ice-cyan (replaces legacy green)
    static let violet = adaptive(0x7C3AED, 0xA78BFA)
    static let dataPink = adaptive(0xEC4899, 0xF472B6)
    static let hardwareRed = adaptive(0xD71921, 0xF43F5E)

    // Dot-matrix ink
    static let dotMatrixOff = adaptiveAlpha(0x111114, 0.08, 0xFFFFFF, 0.08)
    static let dotMatrixOn = adaptiveAlpha(0x111114, 0.86, 0xFFFFFF, 0.88)

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        adaptiveAlpha(light, 1, dark, 1)
    }

    static func adaptiveAlpha(_ light: UInt32, _ lightAlpha: CGFloat, _ dark: UInt32, _ darkAlpha: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: alpha)
        })
    }
}

private struct MetaSelfSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listSectionSpacing(24)
            .environment(\.defaultMinListRowHeight, 52)
            .scrollContentBackground(.hidden)
            .background(MetaSelfStyle.background)
            .foregroundStyle(MetaSelfStyle.ink)
            .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
            .tint(MetaSelfStyle.accent)
    }
}

/// Shared entry geometry: a quiet tinted icon, clear title, and useful subtitle.
struct MetaSelfEntryLabel: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title2.weight(.medium))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(width: 48, height: 48)
                .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 17))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                if !detail.isEmpty {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }
}

private struct MetaSelfRowSurface: ViewModifier {
    func body(content: Content) -> some View {
        content.listRowBackground(MetaSelfStyle.surface)
    }
}

extension View {
    func metaselfSurface() -> some View { modifier(MetaSelfSurface()) }
    func metaselfRowSurface() -> some View { modifier(MetaSelfRowSurface()) }
}
