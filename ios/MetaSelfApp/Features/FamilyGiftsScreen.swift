import MetaSelfCore
import SwiftUI

struct FamilyGiftsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var wrapping
    @State private var gifts: [FamilyGift] = []
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(spacing: GiftStyle.gap) {
                ForEach(GiftRecipient.allCases) { recipient in
                    NavigationLink {
                        GiftRecipientScreen(recipient: recipient, gifts: $gifts)
                            .metaselfZoomDestination(id: recipient, namespace: wrapping, enabled: !reduceMotion)
                    } label: {
                        let count = gifts.count { $0.recipient == recipient }
                        GiftCollectionCover(title: recipient.title, count: count, palette: recipient.palette)
                            .metaselfZoomSource(id: recipient, namespace: wrapping, enabled: !reduceMotion)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityHint("打开礼物清单")
                    .accessibilityIdentifier("gift-recipient-" + recipient.rawValue)
                }
                if let problem {
                    Button {
                        Task { await load() }
                    } label: {
                        Label(problem + " · 重试", systemImage: "arrow.clockwise")
                            .font(.footnote)
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 16)
        }
        .metaselfSurface()
        .navigationTitle("礼物")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
        .onChange(of: session.isNetworkAvailable) { _, online in
            if online { Task { await load() } }
        }
        .refreshable { await session.synchronize(); await load() }
    }

    private func load() async {
        let identity = session.sessionID
        problem = nil
        do {
            let local = try await session.authorized { api, token in
                try await api.familyGifts(accessToken: token)
            }
            guard identity == session.sessionID, !Task.isCancelled else { return }
            gifts = local
            guard session.isNetworkAvailable else { return }
            let records = try await session.authorized { api, token in
                try await api.familyGifts(accessToken: token, refresh: true)
            }
            guard identity == session.sessionID, !Task.isCancelled else { return }
            gifts = records
        } catch {
            guard identity == session.sessionID, !Task.isCancelled else { return }
            problem = "礼物同步暂不可用"
        }
    }
}

private struct GiftRecipientScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened = false
    @State private var adding = false
    let recipient: GiftRecipient
    @Binding var gifts: [FamilyGift]

    var body: some View {
        let collection = gifts.filter { $0.recipient == recipient }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: GiftStyle.gap) {
                GiftUnwrappedHeader(palette: recipient.palette, opened: opened, count: collection.count) {
                    adding = true
                }
                ForEach(collection) { gift in
                    GiftTag(gift: gift, palette: recipient.palette)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 16)
        }
        .metaselfSurface()
        .tint(recipient.palette.ink)
        .navigationTitle(recipient.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: GiftStyle.revealDuration)) { opened = true }
        }
        .sheet(isPresented: $adding) {
            GiftEditor(recipient: recipient) { name, occasion, note in
                let gift = try await session.authorized { api, token in
                    try await api.addFamilyGift(recipient: recipient, name: name, occasion: occasion,
                                                note: note, accessToken: token)
                }
                if !gifts.contains(where: { $0.id == gift.id }) { gifts.insert(gift, at: 0) }
            }
        }
    }
}

private struct GiftTag: View {
    let gift: FamilyGift
    let palette: GiftPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let occasion = gift.occasion, !occasion.isEmpty {
                Label(occasion, systemImage: "tag")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.ink)
            }
            Text(gift.name).font(.headline)
                .accessibilityIdentifier("gift-name-" + gift.id)
            if let note = gift.note, !note.isEmpty {
                Text(note).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(palette.paper, in: GiftStyle.cover)
        .overlay { GiftStyle.cover.strokeBorder(palette.ink.opacity(0.17)).allowsHitTesting(false) }
    }
}

private struct GiftEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var occasion = ""
    @State private var note = ""
    @State private var problem: String?
    @State private var saving = false
    @State private var confirmingDiscard = false
    let recipient: GiftRecipient
    let save: (String, String, String) async throws -> Void

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasDraft: Bool { !name.isEmpty || !occasion.isEmpty || !note.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(recipient.title, systemImage: "tag")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(recipient.palette.ink)
                    VStack(alignment: .leading, spacing: 14) {
                        TextField("礼物名称", text: $name)
                            .font(.headline)
                            .accessibilityIdentifier("gift-editor-name")
                        Divider()
                        TextField("场合（选填）", text: $occasion)
                            .accessibilityIdentifier("gift-editor-occasion")
                        Divider()
                        TextField("想记下的细节（选填）", text: $note, axis: .vertical)
                            .lineLimit(3...8)
                    }
                    .padding(20)
                    .background(recipient.palette.paper, in: HomeStyle.card)
                    .overlay { HomeStyle.card.strokeBorder(recipient.palette.ink.opacity(0.17)).allowsHitTesting(false) }
                    if let problem { Text(problem).font(.footnote).foregroundStyle(MetaSelfStyle.secondary) }
                }
                .padding(HomeStyle.gutter)
                .disabled(saving)
            }
            .scrollDismissesKeyboard(.interactively)
            .metaselfSurface()
            .tint(recipient.palette.ink)
            .navigationTitle("记一份礼物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if hasDraft { confirmingDiscard = true } else { dismiss() } }
                        .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await submit() } }
                        .disabled(!canSave || saving)
                        .accessibilityIdentifier("gift-editor-save")
                }
            }
            .interactiveDismissDisabled(hasDraft || saving)
            .confirmationDialog("放弃这份礼物灵感？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
    }

    private func submit() async {
        guard canSave, !saving else { return }
        saving = true
        problem = nil
        defer { saving = false }
        do {
            try await save(name, occasion, note)
            dismiss()
        } catch { problem = appErrorMessage(error) }
    }
}

private extension GiftRecipient {
    var title: String { self == .elders ? "送给长辈" : "送给恋人" }
    var palette: GiftPalette { self == .elders ? .evergreen : .berry }
}

