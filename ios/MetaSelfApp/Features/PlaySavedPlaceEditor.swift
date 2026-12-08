import MetaSelfCore
import SwiftUI

@MainActor
struct PlaySavedPlaceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var field: Field?
    @State private var draft: PlaySavedPlaceDraft
    @State private var busy = false
    @State private var error: String?
    @State private var confirmDiscard = false
    private enum Field { case name, address, recommendation }

    private let category: PlayPlaceCategory
    private let initial: PlaySavedPlaceDraft
    private let isNew: Bool
    private let onSave: (PlaySavedPlaceDraft) async throws -> Void

    init(
        category: PlayPlaceCategory, place: PlaySavedPlace?, initialRange: PlayOutingRange? = nil,
        onSave: @escaping (PlaySavedPlaceDraft) async throws -> Void
    ) {
        var initial = PlaySavedPlaceDraft(place)
        if category == .outing, place == nil { initial.travelRange = initialRange ?? .nearby }
        self.category = category
        self.initial = initial
        _draft = State(initialValue: initial)
        self.isNew = place == nil
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(category.nameTitle, text: $draft.name)
                        .focused($field, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { field = .address }
                        .accessibilityIdentifier("play-place-name")
                    TextField("地址（选填）", text: $draft.location)
                        .focused($field, equals: .address)
                        .submitLabel(.next)
                        .onSubmit { field = .recommendation }
                        .accessibilityIdentifier("play-place-location")
                    if category == .outing {
                        Picker("出行范围", selection: $draft.travelRange) {
                            if initial.travelRange == nil {
                                Text("待分类").tag(nil as PlayOutingRange?)
                            }
                            ForEach(PlayOutingRange.allCases) { range in
                                Text(range.title).tag(Optional(range))
                            }
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("play-outing-editor-range")
                    }
                }
                .metaselfRowSurface()
                Section {
                    TextField(category.recommendationTitle + "（选填）", text: $draft.recommendation, axis: .vertical)
                        .lineLimit(2...4)
                        .focused($field, equals: .recommendation)
                        .accessibilityIdentifier("play-place-recommendation")
                    TextField("到访笔记（选填）", text: $draft.note, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("play-place-note")
                }
                .metaselfRowSurface()
                if let message = error ?? (draft.name.isEmpty ? nil : draft.validationMessage) {
                    Text(message).font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                        .metaselfRowSurface()
                }
            }
            .metaselfSurface()
            .defaultFocus($field, isNew ? .name : nil)
            .disabled(busy)
            .navigationTitle(isNew ? category.addTitle : category.editTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if draft == initial { dismiss() }
                        else { confirmDiscard = true }
                    }
                    .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if busy {
                        ProgressView().accessibilityLabel("正在保存")
                    } else {
                        Button("保存") { Task { await save() } }
                            .fontWeight(.semibold)
                            .disabled(draft.validationMessage != nil || draft == initial)
                    }
                }
            }
            .confirmationDialog("放弃本次修改？", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(busy || draft != initial)
    }

    private func save() async {
        guard !busy, draft.validationMessage == nil else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await onSave(draft)
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}
