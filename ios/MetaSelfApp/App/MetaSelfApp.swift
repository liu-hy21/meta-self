import SwiftData
import SwiftUI

@main @MainActor
struct MetaSelfApp: App {
    @State private var session = AppSession()
    @State private var connectivity = Connectivity()
    private let cache = try? ModelContainer(for: CachedPlanWorkspace.self)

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
        }
    }

    private var root: some View {
        Group {
            if !session.restored {
                ProgressView("正在恢复会话")
            } else if let active = session.active {
                HomeTabs().id(active.scope)
            } else {
                NavigationStack { LoginScreen() }
            }
        }
        .task { session.restore() }
    }
}

private struct HomeTabs: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("metaself.offlineMode") private var offlineMode = false
    @State private var selectedTab = 1
    // Keep the board implementation available while hiding its tab entry.
    private let showsBoard = false
    private let showsLibrary = false
    var body: some View {
        TabView(selection: $selectedTab) {
            if showsBoard {
              NavigationStack { AnnualPlanScreen().metaselfSurface() }
                .tag(0)
                .tabItem { Label("看板", systemImage: "rectangle.grid.1x2") }
            }
            NavigationStack { FamilyScreen() }
                .tag(1)
                .tabItem { Label("家庭", systemImage: "house") }
            NavigationStack { PlayHubScreen() }
                .tag(2)
                .tabItem { Label("玩转", systemImage: "map") }
            NavigationStack { AccountScreen() }
                .tag(3)
                .tabItem { Label("个人", systemImage: "person.crop.circle") }
            if showsLibrary {
              NavigationStack { LibraryScreen().metaselfSurface() }
                .tag(4)
                .tabItem { Label("资料库", systemImage: "archivebox") }
            }
        }
        .task(id: connectivity.isOnline && !offlineMode) {
            session.isNetworkAvailable = connectivity.isOnline && !offlineMode
            await session.refreshOfflineStatus()
            if session.isNetworkAvailable { await session.synchronize() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && session.isNetworkAvailable { Task { await session.synchronize() } }
        }
    }
}

// One app-wide visual system. Navigation sections do not own colors.
enum MetaSelfStyle {
    static let background = adaptive(0xF4F5F2, 0x151714)
    static let surface = adaptive(0xFFFFFF, 0x21241E)
    static let ink = adaptive(0x272B25, 0xF1F3ED)
    static let secondary = adaptive(0x60665D, 0xB4BDB0)
    static let accent = adaptive(0x52653A, 0xC0D39D)
    static let featuredSurface = adaptive(0xFCFDF9, 0x262B23)
    static let highlight = adaptive(0xE7EDDE, 0x384331)
    static let onAccent = adaptive(0xFFFFFF, 0x212619)
    static let selection = accent.opacity(0.09)
    static let border = ink.opacity(0.10)

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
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
