import PhotosUI
import SwiftUI

struct ShowcaseExperienceView: View {
    let store: ShowcaseStore
    let onConvertedToDraft: () -> Void

    @State private var selectedCategory: ExperienceCategory? = nil
    @State private var randomPickID: String? = nil
    @State private var activeExperience: ExperienceIdea?
    @State private var showingAddExperience = false
    @State private var showingRewardEditor = false

    private var filteredExperiences: [ExperienceIdea] {
        store.workspace.experiences.filter { item in
            selectedCategory == nil || item.category == selectedCategory
        }
    }

    private var pendingExperiences: [ExperienceIdea] {
        filteredExperiences.filter { !$0.isCompleted }
    }

    private var completedExperiences: [ExperienceIdea] {
        filteredExperiences.filter(\.isCompleted)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HomeStyle.gap) {
            motivationRewardCard
            randomInspirationCard
            experiencePoolCard
            if !completedExperiences.isEmpty || !store.workspace.rewardGoal.redeemedHistory.isEmpty {
                footprintAndRewardsCard
            }
        }
        .sheet(item: $activeExperience) { item in
            ExperienceDetailSheet(store: store, experience: item, onConvertedToDraft: onConvertedToDraft)
        }
        .sheet(isPresented: $showingAddExperience) {
            ExperienceEditorSheet(store: store)
        }
        .sheet(isPresented: $showingRewardEditor) {
            RewardGoalEditorSheet(store: store)
        }
    }

    // MARK: - 1. Experience Motivation & Self-Reward Card

    private var motivationRewardCard: some View {
        let target = max(1, store.workspace.rewardGoal.targetCount)
        let current = store.currentCycleProgress
        let fraction = min(1.0, Double(current) / Double(target))

        return TactileCard(padding: 16, spacing: 12, ambientGlow: MetaSelfStyle.amber, isElevated: true) {
            TactileSectionHeader(title: "体验激励进度", symbol: "sparkles", tint: MetaSelfStyle.amber) {
                Button("设定奖励") {
                    showingRewardEditor = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityIdentifier("experience-edit-reward")
            }

            HStack(spacing: 12) {
                metricBox(value: "\(store.completedExperienceCount)", label: "已解锁体验")
                metricBox(value: "\(store.convertedExperienceCount)", label: "已转展示面")
                metricBox(value: "\(current)/\(target)", label: "本轮奖励进度")
            }

            TactileProgressTrack(fraction: fraction, tint: MetaSelfStyle.amber)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("达成 \(target) 次真实体验奖励自己")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                    Text(store.workspace.rewardGoal.rewardTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                }
                Spacer()
                if store.canRedeemReward {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        store.redeemReward()
                    } label: {
                        Text("兑现奖励")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(MetaSelfStyle.amber, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("experience-redeem-reward")
                }
            }
        }
    }

    private func metricBox(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(MetaSelfStyle.ink)
            Text(label)
                .font(.caption2)
                .foregroundStyle(MetaSelfStyle.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .tactileRecessed(radius: 12)
    }

    // MARK: - 2. Random Experience Picker

    private var randomInspirationCard: some View {
        let uncompleted = store.workspace.experiences.filter { !$0.isCompleted }
        let picked = uncompleted.first { $0.id == randomPickID } ?? uncompleted.first

        return TactileCard(padding: 16, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("今天去体验什么？")
                        .font(.headline)
                    Text("先过好自己的生活，顺手留下真实生活切片")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if let next = uncompleted.filter({ $0.id != randomPickID }).randomElement() ?? uncompleted.randomElement() {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            randomPickID = next.id
                        }
                    }
                } label: {
                    Label("换一个", systemImage: "dice")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .tactileRecessed(radius: 10)
                }
                .buttonStyle(.plain)
                .disabled(uncompleted.isEmpty)
                .accessibilityIdentifier("experience-random-btn")
            }

            if let picked {
                Button {
                    activeExperience = picked
                } label: {
                    HStack(spacing: 12) {
                        HomeGlowIcon(symbol: picked.category.symbol, tint: picked.category.tint, size: 20)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(picked.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .multilineTextAlignment(.leading)
                            Text("\(picked.category.title) · \(picked.location)")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Spacer()
                        TactileChevronBadge()
                    }
                    .padding(12)
                    .tactileRecessed(radius: 14)
                }
                .buttonStyle(MetaSelfHomePressStyle())
            } else {
                Text("当前灵感池已全部打卡完成！可以点下方「+ 新增灵感」补充新场景。")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }

    // MARK: - 3. High-Value Experience Inspiration Pool

    private var experiencePoolCard: some View {
        TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "高价值生活体验池", symbol: "map", tint: MetaSelfStyle.coral) {
                Button {
                    showingAddExperience = true
                } label: {
                    Label("新增灵感", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .tactileRecessed(radius: 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("experience-add-btn")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(title: "全部", isSelected: selectedCategory == nil) {
                        selectedCategory = nil
                    }
                    ForEach(ExperienceCategory.allCases) { cat in
                        categoryChip(title: cat.title, isSelected: selectedCategory == cat) {
                            selectedCategory = cat
                        }
                    }
                }
            }

            if pendingExperiences.isEmpty {
                Text("该分类下暂无待体验灵感。")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                ForEach(pendingExperiences) { idea in
                    Button {
                        activeExperience = idea
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            HomeGlowIcon(symbol: idea.category.symbol, tint: idea.category.tint, size: 17)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(idea.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .multilineTextAlignment(.leading)
                                Text(idea.shootingTip)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            TactileChevronBadge()
                        }
                        .padding(12)
                        .tactileRecessed(radius: 14)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("experience-idea-\(idea.id)")
                }
            }
        }
    }

    // MARK: - 4. Completed Footprint & Redeemed Rewards

    private var footprintAndRewardsCard: some View {
        TactileCard(padding: 16, spacing: 10) {
            TactileSectionHeader(title: "已解锁体验足迹", symbol: "checkmark.seal", tint: MetaSelfStyle.mint) {
                Text("\(completedExperiences.count) 项")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            ForEach(completedExperiences) { item in
                Button {
                    activeExperience = item
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(MetaSelfStyle.mint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Text(item.category.title)
                                if item.convertedPostID != nil {
                                    Text("· 已转展示面草稿")
                                        .foregroundStyle(MetaSelfStyle.violet)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Spacer()
                        TactileChevronBadge()
                    }
                    .padding(10)
                    .tactileRecessed(radius: 12)
                }
                .buttonStyle(.plain)
            }

            if !store.workspace.rewardGoal.redeemedHistory.isEmpty {
                Divider().overlay(MetaSelfStyle.border)
                VStack(alignment: .leading, spacing: 4) {
                    Text("奖励兑现记录")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.amber)
                    ForEach(store.workspace.rewardGoal.redeemedHistory, id: \.self) { line in
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }
        }
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(isSelected ? MetaSelfStyle.accent : MetaSelfStyle.surfaceRecessed, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Experience Detail & Complete / Convert Sheet

private struct ExperienceDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    let experience: ExperienceIdea
    let onConvertedToDraft: () -> Void

    @State private var feelingNote: String
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var stagedPhotoFilename: String?

    init(store: ShowcaseStore, experience: ExperienceIdea, onConvertedToDraft: @escaping () -> Void) {
        self.store = store
        self.experience = experience
        self.onConvertedToDraft = onConvertedToDraft
        _feelingNote = State(initialValue: experience.feelingNote)
        _stagedPhotoFilename = State(initialValue: experience.photoFilename)
    }

    private var liveItem: ExperienceIdea {
        store.workspace.experiences.first { $0.id == experience.id } ?? experience
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomeStyle.gap) {
                    TactileCard(padding: 16, spacing: 8, ambientGlow: liveItem.category.tint, isElevated: true) {
                        HStack(spacing: 10) {
                            HomeGlowIcon(symbol: liveItem.category.symbol, tint: liveItem.category.tint, size: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(liveItem.title).font(.headline)
                                Text("\(liveItem.category.title) · \(liveItem.location)")
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                    }

                    TactileCard(padding: 16, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("氛围与构图提示")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.amber)
                            Text(liveItem.shootingTip.isEmpty ? "保持自然松弛、低视觉噪声。" : liveItem.shootingTip)
                                .font(.subheadline)
                        }
                        Divider().overlay(MetaSelfStyle.border)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("可得性钩子灵感")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.mint)
                            Text(liveItem.hookTip.isEmpty ? "留一个轻松的体验细节，降低互动门槛。" : liveItem.hookTip)
                                .font(.subheadline)
                        }
                    }

                    TactileCard(padding: 16, spacing: 10) {
                        Text("本次体验记录（可选）")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                        TextField("记录真实感受或顺手拍到的瞬间…", text: $feelingNote, axis: .vertical)
                            .lineLimit(2...5)
                            .padding(10)
                            .tactileRecessed(radius: 10)

                        if let img = store.loadImage(named: stagedPhotoFilename) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 180)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label("附带体验实拍照片（离线可用）", systemImage: "photo.badge.plus")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .tactileRecessed(radius: 12)
                        }
                    }

                    VStack(spacing: 10) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            store.toggleExperienceCompleted(
                                id: liveItem.id,
                                feelingNote: feelingNote,
                                photoFilename: stagedPhotoFilename
                            )
                            dismiss()
                        } label: {
                            Text(liveItem.isCompleted ? "取消完成标记" : "标记已完成此次体验")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.onAccent)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(liveItem.isCompleted ? MetaSelfStyle.secondary : MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("experience-complete-btn")

                        if liveItem.convertedPostID == nil {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                var updated = liveItem
                                updated.feelingNote = feelingNote
                                updated.photoFilename = stagedPhotoFilename
                                store.saveExperience(updated)
                                store.convertExperienceToDraft(experienceID: liveItem.id)
                                dismiss()
                                onConvertedToDraft()
                            } label: {
                                Label("一键转为展示面草稿", systemImage: "arrow.right.circle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.violet)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .tactileRecessed(radius: 14)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("experience-convert-draft-btn")
                        }

                        Button("删除此灵感", role: .destructive) {
                            store.deleteExperience(id: liveItem.id)
                            dismiss()
                        }
                        .font(.footnote)
                        .padding(.top, 4)
                    }
                }
                .padding(HomeStyle.gutter)
            }
            .metaselfSurface()
            .navigationTitle("体验详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = try? store.saveImageData(data) {
                        stagedPhotoFilename = file
                    }
                    pickedPhoto = nil
                }
            }
        }
    }
}

// MARK: - Add Experience Idea Sheet

private struct ExperienceEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State private var title = ""
    @State private var category: ExperienceCategory = .cafe
    @State private var location = ""
    @State private var shootingTip = ""
    @State private var hookTip = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("体验主题") {
                    TextField("想体验什么（如：去独立书店看设计杂志）", text: $title)
                    Picker("场景分类", selection: $category) {
                        ForEach(ExperienceCategory.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("地点 / 区域（可选）", text: $location)
                }
                Section("顺手出片提示（可选）") {
                    TextField("氛围与构图提示", text: $shootingTip, axis: .vertical).lineLimit(2...4)
                    TextField("互动钩子灵感", text: $hookTip, axis: .vertical).lineLimit(2...4)
                }
            }
            .navigationTitle("新增体验灵感")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.saveExperience(ExperienceIdea(
                            id: "exp-\(UUID().uuidString.prefix(8))",
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: category,
                            location: location.isEmpty ? "待探索" : location,
                            shootingTip: shootingTip,
                            hookTip: hookTip,
                            isCompleted: false,
                            completedAt: nil,
                            feelingNote: "",
                            photoFilename: nil,
                            convertedPostID: nil
                        ))
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - Reward Goal Editor Sheet

private struct RewardGoalEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State private var targetCount: Int
    @State private var rewardTitle: String

    init(store: ShowcaseStore) {
        self.store = store
        _targetCount = State(initialValue: store.workspace.rewardGoal.targetCount)
        _rewardTitle = State(initialValue: store.workspace.rewardGoal.rewardTitle)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("自定义体验激励规则") {
                    Stepper("每完成 \(targetCount) 次真实体验解锁", value: $targetCount, in: 1...20)
                    TextField("奖励自己的内容（如：买一件心愿单品）", text: $rewardTitle, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("设定体验奖励")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.updateRewardGoal(targetCount: targetCount, rewardTitle: rewardTitle)
                        dismiss()
                    }
                }
            }
        }
    }
}
