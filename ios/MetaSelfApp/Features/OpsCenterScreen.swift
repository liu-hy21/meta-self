import MetaSelfCore
import SwiftUI

/// Ultra-minimal human-facing Ops Center inside Settings.
/// Deep analytics, percentiles, heatmaps, and diagnostics are exposed to AI Agents via the `ops` MCP domain.
@MainActor
struct OpsCenterScreen: View {
    @Environment(AppSession.self) private var session
    @State private var window = "7d"
    @State private var summary = OpsSummary()
    @State private var isRemote = false
    @State private var isLoading = false
    @State private var isDiagnosing = false
    @State private var selectedNote: OpsNote?

    private var telemetry: TelemetryStore? {
        guard let scope = session.active?.scope else { return nil }
        return TelemetryStore.shared(for: scope)
    }

    private var scoreColor: Color {
        if summary.healthScore >= 90 { return MetaSelfStyle.mint }
        if summary.healthScore >= 70 { return MetaSelfStyle.amber }
        return MetaSelfStyle.hardwareRed
    }

    var body: some View {
        ScrollView {
            VStack(spacing: HomeStyle.gap) {
                Picker("周期", selection: $window) {
                    Text("24h").tag("24h")
                    Text("7天").tag("7d")
                    Text("30天").tag("30d")
                }
                .pickerStyle(.segmented)

                healthCard

                HomeAdaptiveColumns {
                    kpiTile(title: "事件", value: "\(summary.totalEvents)", tint: MetaSelfStyle.info)
                } trailing: {
                    kpiTile(title: "API 成功率", value: String(format: "%.1f%%", summary.apiSuccessRate), tint: MetaSelfStyle.mint)
                }

                HomeAdaptiveColumns {
                    kpiTile(title: "MCP 调用", value: "\(summary.mcpCalls)", tint: MetaSelfStyle.violet)
                } trailing: {
                    kpiTile(title: "待处理告警", value: "\(summary.openAlerts)", tint: summary.openAlerts > 0 ? MetaSelfStyle.hardwareRed : MetaSelfStyle.secondary)
                }

                if !summary.alerts.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(summary.alerts) { alert in
                            alertRow(alert)
                        }
                    }
                }

                if !summary.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(summary.notes) { note in
                            Button {
                                selectedNote = note
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.text")
                                        .foregroundStyle(MetaSelfStyle.amber)
                                    Text(note.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(MetaSelfStyle.ink)
                                        .lineLimit(1)
                                    Spacer()
                                    TactileChevronBadge()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, isElevated: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: HomeStyle.gap) {
                    Button {
                        Task { await runDiagnostics() }
                    } label: {
                        HStack(spacing: 8) {
                            if isDiagnosing {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "stethoscope")
                            }
                            Text("立即自检")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, isElevated: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(isDiagnosing)

                    NavigationLink {
                        OpsRecentEventsScreen(telemetry: telemetry)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "list.bullet.rectangle")
                            Text("最近事件")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, isElevated: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(MetaSelfStyle.background)
        .navigationTitle("运营中心")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await load()
        }
        .task(id: window) {
            await load()
        }
        .sheet(item: $selectedNote) { note in
            NavigationStack {
                ScrollView {
                    Text(note.content)
                        .font(.body)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(HomeStyle.gutter)
                }
                .background(MetaSelfStyle.background)
                .navigationTitle(note.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { selectedNote = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var healthCard: some View {
        let pending = telemetry?.pendingEvents.count ?? 0
        return HStack(spacing: 16) {
            HStack(spacing: 10) {
                Circle()
                    .fill(scoreColor)
                    .frame(width: 12, height: 12)
                Text("\(summary.healthScore)")
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.ink)
            }
            Spacer()
            if pending > 0 {
                Button {
                    Task {
                        if let telemetry { await telemetry.flush(session: session) }
                        await load()
                    }
                } label: {
                    Text("待传 \(pending)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.amber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(MetaSelfStyle.amber.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                Text(isRemote ? "已同步" : "本机")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isRemote ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: scoreColor, isElevated: false)
    }

    private func kpiTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, isElevated: false)
    }

    private func alertRow(_ alert: OpsAlert) -> some View {
        let color: Color = alert.severity == "critical" ? MetaSelfStyle.hardwareRed : MetaSelfStyle.amber
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(alert.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Spacer()
                if alert.occurrenceCount > 1 {
                    Text("×\(alert.occurrenceCount)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            HStack(spacing: 10) {
                if alert.status == "open" {
                    Button("确认") {
                        Task { await setAlertStatus(alert, status: "acknowledged") }
                    }
                    .buttonStyle(.bordered)
                }
                Button("解决") {
                    Task { await setAlertStatus(alert, status: "resolved") }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, ambientGlow: color, isElevated: false)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        if let telemetry { await telemetry.flush(session: session) }
        do {
            let remote = try await session.authorized { try await $0.opsSummary(window: window, accessToken: $1) }
            summary = remote
            isRemote = true
        } catch {
            isRemote = false
            if let telemetry {
                summary = telemetry.localFallbackSummary(window: window)
            }
        }
    }

    private func runDiagnostics() async {
        isDiagnosing = true
        defer { isDiagnosing = false }
        if let updated = try? await session.authorized({ try await $0.runOpsDiagnostics(accessToken: $1) }) {
            summary = updated
            isRemote = true
        }
    }

    private func setAlertStatus(_ alert: OpsAlert, status: String) async {
        _ = try? await session.authorized { try await $0.updateOpsAlert(id: alert.id, status: status, accessToken: $1) }
        await load()
    }
}

@MainActor
private struct OpsRecentEventsScreen: View {
    @Environment(AppSession.self) private var session
    let telemetry: TelemetryStore?
    @State private var remoteEvents: [OpsEventRecord] = []
    @State private var isRemote = false

    var body: some View {
        List {
            if isRemote {
                ForEach(remoteEvents) { e in
                    eventRow(source: e.source, name: e.name, ok: e.success, ms: e.durationMs, at: e.occurredAt)
                }
            } else if let local = telemetry?.recentLocalEvents, !local.isEmpty {
                ForEach(local) { e in
                    eventRow(source: e.source, name: e.name, ok: e.success, ms: e.durationMs, at: e.occurredAt)
                }
            } else {
                ContentUnavailableView("暂无事件", systemImage: "list.bullet.rectangle")
                    .listRowBackground(Color.clear)
            }
        }
        .metaselfSurface()
        .navigationTitle("最近事件")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let page = try? await session.authorized({ try await $0.opsEvents(limit: 50, accessToken: $1) }) {
                remoteEvents = page.items
                isRemote = true
            }
        }
    }

    private func eventRow(source: String, name: String, ok: Bool, ms: Int?, at: Date) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(ok ? MetaSelfStyle.mint : MetaSelfStyle.hardwareRed)
                .frame(width: 7, height: 7)
            Text(name)
                .font(.subheadline.monospaced())
                .foregroundStyle(MetaSelfStyle.ink)
                .lineLimit(1)
            Spacer()
            if let ms {
                Text("\(ms)ms")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            Text(source)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
        }
        .metaselfRowSurface()
    }
}
