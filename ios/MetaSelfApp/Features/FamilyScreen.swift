import MetaSelfCore
import SwiftData
import SwiftUI

struct FamilyScreen: View {
    @Environment(AppSession.self) private var session
    let scope: String

    var body: some View {
        MetaSelfHomeCanvas(title: "家庭") {
            if session.isCardVisible(.kitchen) {
                HomePortalLink(title: "厨房", hint: "食材、菜谱与烹饪流程") {
                    KitchenWorkspaceScreen()
                } label: {
                    HomeHeroCard(
                        title: "厨房",
                        symbol: "fork.knife",
                        accent: MetaSelfStyle.amber,
                        height: HomeStyle.featureHeight
                    ) {
                        KitchenHeroHairlineMotif()
                    }
                }
            }

            if session.isCardVisible(.chores) && session.isCardVisible(.support) {
                HomeAdaptiveColumns {
                    choresEntry(asRow: false)
                } trailing: {
                    supportEntry(asRow: false)
                }
            } else if session.isCardVisible(.chores) {
                choresEntry(asRow: true)
            } else if session.isCardVisible(.support) {
                supportEntry(asRow: true)
            }

            if session.isCardVisible(.renovation) {
                HomePortalLink(title: "装修知识", hint: "按阶段查装修攻略与现场核对清单") {
                    RenovationKnowledgeScreen(scope: scope)
                } label: {
                    HomeModuleBar(title: "装修知识", symbol: "hammer", accent: MetaSelfStyle.coral)
                }
            }

            if session.isCardVisible(.gifts) {
                HomePortalLink(title: "礼物", hint: "送长辈与送恋人的礼物灵感") {
                    FamilyGiftsScreen()
                } label: {
                    HomeGiftBanner(
                        title: "礼物",
                        leadingImage: "GiftEldersCover",
                        trailingImage: "GiftPartnerCover",
                        height: 118
                    )
                }
            }

            if session.isCardVisible(.householdAssets) {
                HomePortalLink(title: "家庭资产", hint: "物品、人民币估值和价值分布") {
                    HouseholdAssetsScreen()
                } label: {
                    HomeModuleBar(
                        title: "家庭资产",
                        symbol: "square.grid.2x2",
                        accent: MetaSelfStyle.violet,
                        height: HomeStyle.rowHeight
                    )
                }
            }
        }
    }

    private func choresEntry(asRow: Bool) -> some View {
        HomePortalLink(title: "家务", hint: "安排与记录日常家务") {
            ChoresWorkspaceScreen()
        } label: {
            if asRow {
                HomeModuleBar(title: "家务", symbol: "checklist", accent: MetaSelfStyle.mint)
            } else {
                HomeModuleCard(
                    title: "家务",
                    symbol: "checklist",
                    accent: MetaSelfStyle.mint,
                    height: HomeStyle.tileHeight
                )
            }
        }
    }

    private func supportEntry(asRow: Bool) -> some View {
        HomePortalLink(title: "客服", hint: "设备、售后与联系方式") {
            SupportWorkspaceScreen()
        } label: {
            if asRow {
                HomeModuleBar(title: "客服", symbol: "headphones", accent: MetaSelfStyle.info)
            } else {
                HomeModuleCard(
                    title: "客服",
                    symbol: "headphones",
                    accent: MetaSelfStyle.info,
                    height: HomeStyle.tileHeight
                )
            }
        }
    }
}

private struct KitchenHeroHairlineMotif: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width - 54, y: size.height * 0.56)
            let rings: [(radius: CGFloat, dots: Int, opacity: Double, size: CGFloat)] = [
                (18, 12, 0.75, 2.8),
                (34, 20, 0.52, 2.4),
                (52, 28, 0.34, 2.1),
                (72, 36, 0.20, 1.8),
                (94, 44, 0.11, 1.5)
            ]

            let halo = Path(ellipseIn: CGRect(x: center.x - 42, y: center.y - 42, width: 84, height: 84))
            context.fill(
                halo,
                with: .radialGradient(
                    Gradient(colors: [
                        MetaSelfStyle.amber.opacity(colorScheme == .dark ? 0.22 : 0.12),
                        .clear
                    ]),
                    center: center,
                    startRadius: 2,
                    endRadius: 48
                )
            )

            for (ringIndex, ring) in rings.enumerated() {
                for i in 0..<ring.dots {
                    let angle = (Double(i) / Double(ring.dots)) * .pi * 2
                    let x = center.x + CGFloat(cos(angle)) * ring.radius
                    let y = center.y + CGFloat(sin(angle)) * ring.radius
                    let rect = CGRect(
                        x: x - ring.size / 2,
                        y: y - ring.size / 2,
                        width: ring.size,
                        height: ring.size
                    )
                    let tint = ringIndex <= 1 ? MetaSelfStyle.amber : MetaSelfStyle.dotMatrixOn
                    let alpha = colorScheme == .dark ? ring.opacity : ring.opacity * 0.72
                    context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(alpha)))
                }
            }
        }
    }
}

@MainActor
private struct FamilyLazyScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var world: FamilyWorld?
    @State private var name = ""
    @FocusState private var nameFocused: Bool
    @State private var working = false
    @State private var message: String?
    @State private var cachedSession: UUID?
    @State private var creating = false
    @State private var category: String?
    @State private var addingShopping = false
    @State private var changingItems: Set<String> = []
    @State private var shoppingErrors: [String: String] = [:]
    @State private var addError: String?
    @State private var shoppingStatus: String?
    @State private var revision = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        List {
            if working || message != nil || !connectivity.isOnline {
                Section {
                    if working { ProgressView("正在更新家庭数据") }
                    if !connectivity.isOnline { Label("离线 · 可查看缓存", systemImage: "wifi.slash") }
                    if let message { Text(message).foregroundStyle(.secondary) }
                    if message != nil && connectivity.isOnline {
                        Button("重试") { Task { await load() } }.disabled(working)
                    }
                }.metaselfRowSurface()
            }
            if let world {
                Section("补货清单") {
                    TextField("添加补货物品", text: $name)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { Task { await add() } }
                    Button { Task { await add() } } label: {
                        HStack {
                            Text(addingShopping ? "正在加入…" : addError == nil ? "加入补货" : "重试加入")
                            if addingShopping { ProgressView() }
                        }
                    }
                        .disabled(addingShopping || !changingItems.isEmpty || !connectivity.isOnline || trimmedName.isEmpty || trimmedName.utf16.count > 120)

                    let pending = world.shopping.filter { $0.completedAt == nil }
                    if trimmedName.utf16.count > 120 { Text("物品名称不能超过 120 个字符").font(.caption).foregroundStyle(.red) }
                    if let addError { Text(addError).foregroundStyle(.secondary) }
                    if let shoppingStatus {
                        Label(shoppingStatus, systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    if pending.isEmpty {
                        Text("暂无待补货物品。在上方输入名称，按键盘“完成”即可加入。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(pending) { item in shoppingRow(item) }
                }.metaselfRowSurface()
                let purchased = world.shopping.filter { $0.completedAt != nil }
                if !purchased.isEmpty {
                    Section("已购") {
                        ForEach(purchased) { item in shoppingRow(item) }
                    }.metaselfRowSurface()
                }
                Section("常用方案") {
                    Button("新增方案", systemImage: "plus") { creating = true }
                        .disabled(!connectivity.isOnline || working)
                    let categories = FamilyPlanDraft.categories.filter { category in
                        world.plans.contains { $0.category == category }
                    }
                    if categories.count > 1 {
                        Menu {
                            Button("全部") { category = nil }
                            ForEach(categories, id: \.self) { item in
                                Button(item) { category = item }
                            }
                        } label: { LabeledContent("筛选场景", value: category ?? "全部") }
                    }
                    let shown = world.plans.filter { category == nil || $0.category == category }
                    if shown.isEmpty { Text("暂无方案").foregroundStyle(.secondary) }
                    ForEach(shown) { plan in
                        NavigationLink {
                            FamilyPlanScreen(
                                world: $world, id: plan.id, working: working,
                                add: addMaterial, save: savePlan
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(plan.name)
                                Text(plan.category).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.metaselfRowSurface()
            } else if !working {
                Text("联网后可载入补货清单和家庭方案。").foregroundStyle(.secondary)
            }
        }.metaselfSurface()
        .navigationTitle("懒人世界")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await load() } }
        }
        .sheet(isPresented: $creating) {
            FamilyPlanEditor(plan: nil, save: savePlan)
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func shoppingRow(_ item: FamilyShoppingItem) -> some View {
        let completed = item.completedAt != nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    Task { await setPurchased(item, completed: !completed) }
                } label: {
                    Label(item.name, systemImage: completed ? "checkmark.circle.fill" : "circle")
                        .strikethrough(completed)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(completed ? "撤销已购 \(item.name)" : "标记已购 \(item.name)")
                if changingItems.contains(item.id) { ProgressView().accessibilityLabel("正在更新") }
                else if completed {
                    Button("撤销") { Task { await setPurchased(item, completed: false) } }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("撤销购买 \(item.name)")
                }
            }
            if let error = shoppingErrors[item.id] {
                Text(error).font(.subheadline).foregroundStyle(.secondary)
                Button("重试") { Task { await setPurchased(item, completed: !completed) } }
                    .buttonStyle(.borderless)
            }
        }
        .disabled(addingShopping || changingItems.contains(item.id) || !connectivity.isOnline)
    }

    private func setPurchased(_ item: FamilyShoppingItem, completed: Bool) async {
        guard !addingShopping, !changingItems.contains(item.id) else { return }
        changingItems.insert(item.id)
        shoppingErrors[item.id] = nil
        defer { changingItems.remove(item.id) }
        let saved = await update { api, token in
            try await api.setShoppingItem(id: item.id, completed: completed, accessToken: token)
        }
        if saved {
            shoppingStatus = completed ? "已购：\(item.name)，可在已购中撤销。" : "已撤销：\(item.name)"
        } else {
            shoppingErrors[item.id] = "未能更新，物品仍保留原状态。请重试。"
        }
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !working else { return }
        let scope = "family:\(active.scope)"
        let loadedRevision = revision
        if cachedSession != sessionID {
            cachedSession = sessionID
            world = try? AppCache(context: modelContext).load(FamilyWorld.self, scope: scope)
        }
        guard connectivity.isOnline else { return }

        working = true
        message = nil
        defer { working = false }
        do {
            let fresh = try await session.authorized { api, token in
                try await api.familyWorld(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, loadedRevision == revision else { return }
            world = fresh
            try AppCache(context: modelContext).save(fresh, scope: scope)
        } catch is CancellationError {
            return
        } catch {
            if sessionID == session.sessionID { message = appErrorMessage(error) }
        }
    }

    private func add() async {
        let submitted = trimmedName
        guard !addingShopping, changingItems.isEmpty, connectivity.isOnline, !submitted.isEmpty, submitted.utf16.count <= 120 else { return }
        addingShopping = true
        addError = nil
        defer { addingShopping = false }
        let added = await update { api, token in
            try await api.addShoppingItem(name: submitted, accessToken: token)
        }
        if added && trimmedName == submitted {
            name = ""
            nameFocused = false
            shoppingStatus = "已加入补货：\(submitted)"
        }
        if !added { addError = "加入失败，输入已保留，请重试。" }
    }

    private func addMaterial(_ name: String) async -> Bool {
        guard !addingShopping, changingItems.isEmpty else { return false }
        addingShopping = true
        defer { addingShopping = false }
        return await update { api, token in
            try await api.addShoppingItem(name: name, accessToken: token)
        }
    }

    private func savePlan(_ draft: FamilyPlanDraft, _ id: String?) async throws {
        guard let active = session.active, let sessionID = session.sessionID,
              !working, connectivity.isOnline
        else { throw APIError.invalidResponse }
        working = true
        defer { working = false }
        let plan = try await session.authorized { try await $0.saveFamilyPlan(draft, id: id, accessToken: $1) }
        guard sessionID == session.sessionID, var current = world else { throw CancellationError() }
        if let index = current.plans.firstIndex(where: { $0.id == plan.id }) {
            current.plans[index] = plan
        } else {
            current.plans.append(plan)
            category = nil
        }
        store(current, scope: "family:\(active.scope)")
    }

    private func store(_ current: FamilyWorld, scope: String) {
        revision += 1
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { world = current }
        do {
            try AppCache(context: modelContext).save(current, scope: scope)
        } catch {
            message = "服务器已保存，本机缓存暂时无法更新。"
        }
    }

    @discardableResult
    private func update(
        _ operation: (APIClient, String) async throws -> FamilyShoppingItem
    ) async -> Bool {
        guard let active = session.active, let sessionID = session.sessionID,
              world != nil, connectivity.isOnline else { return false }

        do {
            let item = try await session.authorized(operation)
            guard sessionID == session.sessionID, var current = world else { return false }
            if let index = current.shopping.firstIndex(where: { $0.id == item.id }) {
                current.shopping[index] = item
            } else {
                current.shopping.append(item)
            }
            store(current, scope: "family:\(active.scope)")
            return true
        } catch {
            return false
        }
    }
}

private struct FamilyPlanScreen: View {
    @Environment(Connectivity.self) private var connectivity
    @Binding var world: FamilyWorld?
    @State private var editing = false
    @State private var adding: String?
    @State private var message: String?
    let id: String
    let working: Bool
    let add: (String) async -> Bool
    let save: (FamilyPlanDraft, String?) async throws -> Void

    private var plan: FamilyPlan? { world?.plans.first { $0.id == id } }

    var body: some View {
        Group {
            if let plan {
                List {
                    if let message { Text(message).foregroundStyle(.secondary) }
                    if let dishID = plan.dishId {
                        NavigationLink("厨房做法") { KitchenWorkspaceScreen(dishID: dishID) }
                    }
                    Section(plan.category == "吃饭" ? "原材料" : "准备物品") {
                        if let ingredients = plan.ingredients {
                            ForEach(ingredients) { ingredient in ingredientRow(ingredient) }
                            if ingredients.isEmpty { Text("暂无物品").foregroundStyle(.secondary) }
                        } else {
                            Text(plan.materials.isEmpty ? "暂无物品" : plan.materials)
                        }
                    }.metaselfRowSurface()
                    Section(plan.category == "吃饭" ? "烹饪流程" : "做法") {
                        Text(plan.steps.isEmpty ? "暂无做法" : plan.steps)
                    }.metaselfRowSurface()
                }.metaselfSurface()
                .navigationTitle(plan.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("编辑") { editing = true }.disabled(!connectivity.isOnline || working)
                }
                .sheet(isPresented: $editing) {
                    FamilyPlanEditor(plan: plan, save: save)
                }
            } else {
                ContentUnavailableView("找不到方案", systemImage: "list.bullet")
            }
        }
    }

    private func ingredientRow(_ ingredient: FamilyPlan.Ingredient) -> some View {
        let added = world?.shopping.contains { item in
            item.completedAt == nil && (item.normalized ?? item.name) == ingredient.normalized
        } ?? false
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(ingredient.name)
                if !ingredient.amount.isEmpty { Text(ingredient.amount).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            Button(added ? "已加入" : "补货") {
                adding = ingredient.id
                Task {
                    let saved = await add(ingredient.name)
                    message = saved ? nil : "补货未保存，请重试。"
                    adding = nil
                }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(added ? "已加入 \(ingredient.name)" : "补货 \(ingredient.name)")
            .disabled(added || adding != nil || working || !connectivity.isOnline)
        }
    }
}

private struct FamilyPlanEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FamilyPlanDraft
    @State private var saving = false
    @State private var message: String?
    let initialDraft: FamilyPlanDraft
    @State private var confirmingDiscard = false
    let id: String?
    let save: (FamilyPlanDraft, String?) async throws -> Void

    init(plan: FamilyPlan?, save: @escaping (FamilyPlanDraft, String?) async throws -> Void) {
        id = plan?.id
        self.save = save
        initialDraft = FamilyPlanDraft(plan: plan)
        _draft = State(initialValue: FamilyPlanDraft(plan: plan))
    }

    private var canSave: Bool {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.utf16.count <= 80
            && draft.materials.utf8.count <= 60_000 && draft.steps.utf8.count <= 60_000
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading) {
                        Text("名称（必填）").font(.subheadline)
                        TextField("输入方案名称", text: $draft.name).accessibilityLabel("名称")
                        if draft.name.utf16.count > 80 { Text("名称不能超过 80 个字符").font(.caption).foregroundStyle(.red) }
                    }
                    if id == nil {
                        Picker("场景", selection: $draft.category) {
                            ForEach(FamilyPlanDraft.categories, id: \.self) { Text($0).tag($0) }
                        }
                    } else {
                        LabeledContent("场景", value: draft.category)
                    }
                }.metaselfRowSurface()
                Section(draft.category == "吃饭" ? "原材料" : "准备物品") {
                    TextField("输入物品", text: $draft.materials, axis: .vertical).lineLimit(4...10)
                }.metaselfRowSurface()
                Section(draft.category == "吃饭" ? "烹饪流程" : "做法") {
                    TextField("输入步骤", text: $draft.steps, axis: .vertical).lineLimit(4...10)
                }.metaselfRowSurface()
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .disabled(saving)
            .metaselfSurface()
            .navigationTitle(id == nil ? "新增方案" : "编辑方案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { if isDirty { confirmingDiscard = true } else { dismiss() } }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存方案") { Task { await submit() } }
                        .disabled(saving || !canSave)
                }
            }
            .interactiveDismissDisabled(saving || isDirty)
            .confirmationDialog("放弃未保存的方案？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
    }

    private var isDirty: Bool {
        draft.name != initialDraft.name || draft.category != initialDraft.category
            || draft.materials != initialDraft.materials || draft.steps != initialDraft.steps
    }

    @MainActor
    private func submit() async {
        guard !saving, canSave else { return }
        saving = true
        defer { saving = false }
        do {
            try await save(draft, id)
            dismiss()
        } catch {
            message = appErrorMessage(error)
        }
    }
}
