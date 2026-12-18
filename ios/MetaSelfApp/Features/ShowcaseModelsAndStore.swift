import CryptoKit
import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - Sub-Mode under Showcase Tab

enum ShowcaseSubMode: String, CaseIterable, Identifiable {
    case management
    case issues

    var id: String { rawValue }

    var title: String {
        switch self {
        case .management: "展示面管理"
        case .issues: "展示面问题"
        }
    }

    var symbol: String {
        switch self {
        case .management: "rectangle.grid.2x2"
        case .issues: "exclamationmark.bubble"
        }
    }

    var accent: Color {
        switch self {
        case .management: MetaSelfStyle.violet
        case .issues: MetaSelfStyle.coral
        }
    }
}

// MARK: - Part 1: Showcase Management Models

enum ShowcasePlatform: String, Codable, CaseIterable, Identifiable {
    case wechat
    case xiaohongshu
    case douyin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wechat: "微信"
        case .xiaohongshu: "小红书"
        case .douyin: "抖音"
        }
    }

    var positioning: String {
        switch self {
        case .wechat: "私域终极承接 · 每条都加分"
        case .xiaohongshu: "审美图文 · 吸引同频私信"
        case .douyin: "动态氛围 · 扩大同城触达"
        }
    }

    var tint: Color {
        switch self {
        case .wechat: MetaSelfStyle.mint
        case .xiaohongshu: MetaSelfStyle.hardwareRed
        case .douyin: MetaSelfStyle.violet
        }
    }

    var supportsDMTracking: Bool {
        self == .xiaohongshu || self == .douyin
    }
}

struct ShowcaseAccountProfile: Codable, Equatable, Identifiable {
    var id: String { platform.rawValue }
    var platform: ShowcasePlatform
    var nickname: String
    var bio: String
    var toneNotes: String
    var avatarFilename: String?
    var coverFilename: String?
}

enum ShowcaseContentType: String, Codable, CaseIterable, Identifiable {
    case scenery   // 空镜生活状态 (目标 85%)
    case portrait  // 个人出镜 · 仅半脸/口罩/氛围 (目标 15%, 上限 20%)

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scenery: "空镜生活"
        case .portrait: "半脸出镜"
        }
    }

    var tint: Color {
        switch self {
        case .scenery: MetaSelfStyle.mint
        case .portrait: MetaSelfStyle.coral
        }
    }
}

enum ShowcasePostStatus: String, Codable, CaseIterable, Identifiable {
    case draft
    case published

    var id: String { rawValue }

    var title: String {
        switch self {
        case .draft: "草稿"
        case .published: "已发布"
        }
    }
}

struct ShowcasePost: Codable, Equatable, Identifiable {
    var id: String
    var platform: ShowcasePlatform
    var contentType: ShowcaseContentType
    var status: ShowcasePostStatus
    var title: String
    var caption: String
    var singleSignal: String       // 隐性单身信号
    var availabilityHook: String   // 可得性互动钩子
    var retouchNotes: String       // AI / 软件精修参数或 Prompt
    var isMaskedConfirmed: Bool
    var isRetouchedConfirmed: Bool
    var isNonCommercialConfirmed: Bool
    var dmCount: Int
    var photoFilename: String?
    var createdAt: Date
    var publishedAt: Date?

    var passesPreflightChecklist: Bool {
        let maskOK = contentType == .scenery || isMaskedConfirmed
        return maskOK && isRetouchedConfirmed && isNonCommercialConfirmed
    }
}

enum ShowcaseCopyCategory: String, Codable, CaseIterable, Identifiable {
    case hook
    case singleSignal
    case mood
    case bio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hook: "互动钩子"
        case .singleSignal: "单身信号"
        case .mood: "氛围短句"
        case .bio: "主页简介"
        }
    }
}

struct ShowcaseCopyItem: Codable, Equatable, Identifiable {
    var id: String
    var category: ShowcaseCopyCategory
    var platformNote: String
    var text: String
    var usageCount: Int
}

struct ShowcaseMusicItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var artist: String
    var platform: ShowcasePlatform
    var moodTag: String
    var beatDropNote: String
    var usageCount: Int
}

// MARK: - Part 2: Experience Motivation Models

enum ExperienceCategory: String, Codable, CaseIterable, Identifiable {
    case exhibition
    case cafe
    case nightCity
    case sport
    case soloHome
    case weekend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exhibition: "小众艺术展"
        case .cafe: "质感咖啡馆"
        case .nightCity: "城市夜景"
        case .sport: "运动氛围"
        case .soloHome: "居家独处"
        case .weekend: "周末漫游"
        }
    }

    var symbol: String {
        switch self {
        case .exhibition: "photo.artframe"
        case .cafe: "cup.and.saucer"
        case .nightCity: "moon.stars"
        case .sport: "figure.run"
        case .soloHome: "lamp.table"
        case .weekend: "map"
        }
    }

    var tint: Color {
        switch self {
        case .exhibition: MetaSelfStyle.violet
        case .cafe: MetaSelfStyle.amber
        case .nightCity: MetaSelfStyle.info
        case .sport: MetaSelfStyle.mint
        case .soloHome: MetaSelfStyle.coral
        case .weekend: MetaSelfStyle.dataPink
        }
    }
}

struct ExperienceIdea: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var category: ExperienceCategory
    var location: String
    var shootingTip: String       // 氛围与构图提示
    var hookTip: String           // 可得性互动钩子灵感
    var isCompleted: Bool
    var completedAt: Date?
    var feelingNote: String
    var photoFilename: String?
    var convertedPostID: String?
}

struct ExperienceRewardGoal: Codable, Equatable {
    var targetCount: Int          // 每完成 N 次体验解锁一次犒劳
    var rewardTitle: String       // 奖励内容
    var redeemedCount: Int        // 已兑现次数
    var redeemedHistory: [String] // 兑现记录
}

// MARK: - Part 2: Showcase Issues Models

enum ShowcaseIssueStatus: String, Codable, CaseIterable, Identifiable {
    case open
    case resolved

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: "待解决"
        case .resolved: "已解决"
        }
    }

    var tint: Color {
        switch self {
        case .open: MetaSelfStyle.coral
        case .resolved: MetaSelfStyle.mint
        }
    }
}

struct ShowcaseIssue: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var platform: ShowcasePlatform?
    var status: ShowcaseIssueStatus
    var createdAt: Date
    var updatedAt: Date
}

// MARK: - Root Workspace

struct ShowcaseWorkspace: Codable, Equatable {
    var version: Int = 1
    var updatedAt: Date = Date()
    var profiles: [ShowcaseAccountProfile]
    var posts: [ShowcasePost]
    var copies: [ShowcaseCopyItem]
    var music: [ShowcaseMusicItem]
    var experiences: [ExperienceIdea]
    var rewardGoal: ExperienceRewardGoal
    var issues: [ShowcaseIssue] = []

    init(
        version: Int = 1,
        updatedAt: Date = Date(),
        profiles: [ShowcaseAccountProfile],
        posts: [ShowcasePost],
        copies: [ShowcaseCopyItem],
        music: [ShowcaseMusicItem],
        experiences: [ExperienceIdea],
        rewardGoal: ExperienceRewardGoal,
        issues: [ShowcaseIssue] = []
    ) {
        self.version = version
        self.updatedAt = updatedAt
        self.profiles = profiles
        self.posts = posts
        self.copies = copies
        self.music = music
        self.experiences = experiences
        self.rewardGoal = rewardGoal
        self.issues = issues
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        profiles = try c.decodeIfPresent([ShowcaseAccountProfile].self, forKey: .profiles) ?? []
        posts = try c.decodeIfPresent([ShowcasePost].self, forKey: .posts) ?? []
        copies = try c.decodeIfPresent([ShowcaseCopyItem].self, forKey: .copies) ?? []
        music = try c.decodeIfPresent([ShowcaseMusicItem].self, forKey: .music) ?? []
        experiences = try c.decodeIfPresent([ExperienceIdea].self, forKey: .experiences) ?? []
        rewardGoal = try c.decodeIfPresent(ExperienceRewardGoal.self, forKey: .rewardGoal)
            ?? ExperienceRewardGoal(targetCount: 5, rewardTitle: "", redeemedCount: 0, redeemedHistory: [])
        issues = try c.decodeIfPresent([ShowcaseIssue].self, forKey: .issues) ?? []
    }
}

// MARK: - Local-First Showcase Store

@MainActor
@Observable
final class ShowcaseStore {
    let scope: String
    var workspace: ShowcaseWorkspace
    var lastError: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let mediaDir: URL
    @ObservationIgnored private var imageCache: [String: UIImage] = [:]

    private static var instances: [String: ShowcaseStore] = [:]

    static func shared(for scope: String) -> ShowcaseStore {
        if let existing = instances[scope] { return existing }
        let created = ShowcaseStore(scope: scope)
        instances[scope] = created
        return created
    }

    init(scope: String) {
        self.scope = scope
        let digest = SHA256.hash(data: Data(scope.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let folder = base
            .appendingPathComponent("MetaSelfShowcase", isDirectory: true)
            .appendingPathComponent(digest, isDirectory: true)
        self.fileURL = folder.appendingPathComponent("showcase.json")
        self.mediaDir = folder.appendingPathComponent("media", isDirectory: true)

        try? FileManager.default.createDirectory(
            at: mediaDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        if let data = try? Data(contentsOf: fileURL), !data.isEmpty {
            if let decoded = try? Self.decoder.decode(ShowcaseWorkspace.self, from: data) {
                self.workspace = decoded
            } else {
                // Never overwrite an existing local file on decode failure (preserves offline data & avoids wiping server).
                self.workspace = ShowcaseWorkspace.initialSeed()
            }
        } else {
            self.workspace = ShowcaseWorkspace.initialSeed()
            persist()
        }
    }

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            let withFrac = ISO8601DateFormatter()
            withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = withFrac.date(from: raw) { return d }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let d = plain.date(from: raw) { return d }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO8601 date: \(raw)")
        }
        return dec
    }

    func reloadFromDisk() {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty,
              let decoded = try? Self.decoder.decode(ShowcaseWorkspace.self, from: data) else { return }
        self.workspace = decoded
    }

    func persist() {
        workspace.updatedAt = Date()
        do {
            let data = try Self.encoder.encode(workspace)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
            lastError = nil
        } catch {
            lastError = "展示面本机数据保存失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Showcase Issues CRUD

    func upsertIssue(id: String?, title: String, detail: String, platform: ShowcasePlatform?) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let cleanDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        if let id, let idx = workspace.issues.firstIndex(where: { $0.id == id }) {
            workspace.issues[idx].title = cleanTitle
            workspace.issues[idx].detail = cleanDetail
            workspace.issues[idx].platform = platform
            workspace.issues[idx].updatedAt = now
        } else {
            let item = ShowcaseIssue(
                id: UUID().uuidString,
                title: cleanTitle,
                detail: cleanDetail,
                platform: platform,
                status: .open,
                createdAt: now,
                updatedAt: now
            )
            workspace.issues.insert(item, at: 0)
        }
        persist()
    }

    func toggleIssueStatus(id: String) {
        guard let idx = workspace.issues.firstIndex(where: { $0.id == id }) else { return }
        workspace.issues[idx].status = workspace.issues[idx].status == .open ? .resolved : .open
        workspace.issues[idx].updatedAt = Date()
        persist()
    }

    func deleteIssue(id: String) {
        workspace.issues.removeAll { $0.id == id }
        persist()
    }

    // MARK: - Offline Media

    func loadImage(named filename: String?) -> UIImage? {
        guard let filename, !filename.isEmpty else { return nil }
        if let cached = imageCache[filename] { return cached }
        let url = mediaDir.appendingPathComponent(filename)
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        imageCache[filename] = img
        return img
    }

    @discardableResult
    func saveImageData(_ data: Data) throws -> String {
        let filename = "\(UUID().uuidString).jpg"
        let target = mediaDir.appendingPathComponent(filename)
        let bytes: Data
        if let img = UIImage(data: data), let jpeg = img.jpegData(compressionQuality: 0.86) {
            bytes = jpeg
            imageCache[filename] = img
        } else {
            bytes = data
            if let img = UIImage(data: data) { imageCache[filename] = img }
        }
        try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        try bytes.write(to: target, options: [.atomic, .completeFileProtection])
        return filename
    }

    func removeImage(named filename: String?) {
        guard let filename, !filename.isEmpty else { return }
        imageCache.removeValue(forKey: filename)
        try? FileManager.default.removeItem(at: mediaDir.appendingPathComponent(filename))
    }

    // MARK: - Computed Metrics

    var publishedPosts: [ShowcasePost] {
        workspace.posts.filter { $0.status == .published }
    }

    var sceneryRatioPercent: Int {
        let total = publishedPosts.count
        guard total > 0 else { return 85 }
        let scenery = publishedPosts.filter { $0.contentType == .scenery }.count
        return Int(round(Double(scenery) / Double(total) * 100))
    }

    var portraitRatioPercent: Int {
        let total = publishedPosts.count
        guard total > 0 else { return 15 }
        return max(0, 100 - sceneryRatioPercent)
    }

    var isRatioHealthy: Bool {
        portraitRatioPercent <= 20
    }

    var totalDMCount: Int {
        workspace.posts.reduce(0) { $0 + $1.dmCount }
    }

    var completedExperienceCount: Int {
        workspace.experiences.filter(\.isCompleted).count
    }

    var convertedExperienceCount: Int {
        workspace.experiences.filter { $0.convertedPostID != nil }.count
    }

    var currentCycleProgress: Int {
        let target = max(1, workspace.rewardGoal.targetCount)
        let spent = workspace.rewardGoal.redeemedCount * target
        return max(0, completedExperienceCount - spent)
    }

    var canRedeemReward: Bool {
        currentCycleProgress >= max(1, workspace.rewardGoal.targetCount)
    }

    // MARK: - Management Mutations

    func profile(for platform: ShowcasePlatform) -> ShowcaseAccountProfile {
        workspace.profiles.first { $0.platform == platform }
            ?? ShowcaseAccountProfile(platform: platform, nickname: "", bio: "", toneNotes: "")
    }

    func saveProfile(_ updated: ShowcaseAccountProfile) {
        if let idx = workspace.profiles.firstIndex(where: { $0.platform == updated.platform }) {
            workspace.profiles[idx] = updated
        } else {
            workspace.profiles.append(updated)
        }
        persist()
    }

    func savePost(_ post: ShowcasePost) {
        if let idx = workspace.posts.firstIndex(where: { $0.id == post.id }) {
            workspace.posts[idx] = post
        } else {
            workspace.posts.insert(post, at: 0)
        }
        persist()
    }

    func deletePost(id: String) {
        if let existing = workspace.posts.first(where: { $0.id == id }) {
            removeImage(named: existing.photoFilename)
        }
        workspace.posts.removeAll { $0.id == id }
        persist()
    }

    func incrementDM(postID: String) {
        guard let idx = workspace.posts.firstIndex(where: { $0.id == postID }) else { return }
        workspace.posts[idx].dmCount += 1
        persist()
    }

    func saveCopy(_ item: ShowcaseCopyItem) {
        if let idx = workspace.copies.firstIndex(where: { $0.id == item.id }) {
            workspace.copies[idx] = item
        } else {
            workspace.copies.insert(item, at: 0)
        }
        persist()
    }

    func incrementCopyUsage(id: String) {
        guard let idx = workspace.copies.firstIndex(where: { $0.id == id }) else { return }
        workspace.copies[idx].usageCount += 1
        persist()
    }

    func deleteCopy(id: String) {
        workspace.copies.removeAll { $0.id == id }
        persist()
    }

    func saveMusic(_ item: ShowcaseMusicItem) {
        if let idx = workspace.music.firstIndex(where: { $0.id == item.id }) {
            workspace.music[idx] = item
        } else {
            workspace.music.insert(item, at: 0)
        }
        persist()
    }

    func incrementMusicUsage(id: String) {
        guard let idx = workspace.music.firstIndex(where: { $0.id == id }) else { return }
        workspace.music[idx].usageCount += 1
        persist()
    }

    func deleteMusic(id: String) {
        workspace.music.removeAll { $0.id == id }
        persist()
    }

    // MARK: - Experience Motivation Mutations

    func saveExperience(_ idea: ExperienceIdea) {
        if let idx = workspace.experiences.firstIndex(where: { $0.id == idea.id }) {
            workspace.experiences[idx] = idea
        } else {
            workspace.experiences.insert(idea, at: 0)
        }
        persist()
    }

    func toggleExperienceCompleted(id: String, feelingNote: String? = nil, photoFilename: String? = nil) {
        guard let idx = workspace.experiences.firstIndex(where: { $0.id == id }) else { return }
        workspace.experiences[idx].isCompleted.toggle()
        if workspace.experiences[idx].isCompleted {
            workspace.experiences[idx].completedAt = Date()
            if let feelingNote, !feelingNote.isEmpty {
                workspace.experiences[idx].feelingNote = feelingNote
            }
            if let photoFilename {
                workspace.experiences[idx].photoFilename = photoFilename
            }
        } else {
            workspace.experiences[idx].completedAt = nil
        }
        persist()
    }

    func deleteExperience(id: String) {
        if let existing = workspace.experiences.first(where: { $0.id == id }) {
            removeImage(named: existing.photoFilename)
        }
        workspace.experiences.removeAll { $0.id == id }
        persist()
    }

    @discardableResult
    func convertExperienceToDraft(experienceID: String, platform: ShowcasePlatform = .xiaohongshu) -> ShowcasePost? {
        guard let idx = workspace.experiences.firstIndex(where: { $0.id == experienceID }) else { return nil }
        let exp = workspace.experiences[idx]
        let draft = ShowcasePost(
            id: "post-\(UUID().uuidString.prefix(8))",
            platform: platform,
            contentType: .scenery,
            status: .draft,
            title: exp.title,
            caption: exp.feelingNote.isEmpty ? exp.shootingTip : exp.feelingNote,
            singleSignal: "独自探索\(exp.category.title)",
            availabilityHook: exp.hookTip,
            retouchNotes: "低饱和暖调 · 保持真实质感",
            isMaskedConfirmed: true,
            isRetouchedConfirmed: false,
            isNonCommercialConfirmed: true,
            dmCount: 0,
            photoFilename: exp.photoFilename,
            createdAt: Date(),
            publishedAt: nil
        )
        workspace.posts.insert(draft, at: 0)
        workspace.experiences[idx].convertedPostID = draft.id
        if !workspace.experiences[idx].isCompleted {
            workspace.experiences[idx].isCompleted = true
            workspace.experiences[idx].completedAt = Date()
        }
        persist()
        return draft
    }

    func updateRewardGoal(targetCount: Int, rewardTitle: String) {
        workspace.rewardGoal.targetCount = max(1, targetCount)
        workspace.rewardGoal.rewardTitle = rewardTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        persist()
    }

    func redeemReward() {
        guard canRedeemReward else { return }
        let dateText = Date().formatted(date: .abbreviated, time: .omitted)
        let title = workspace.rewardGoal.rewardTitle.isEmpty ? "一次品质犒劳" : workspace.rewardGoal.rewardTitle
        workspace.rewardGoal.redeemedCount += 1
        workspace.rewardGoal.redeemedHistory.insert("\(dateText) · 已兑现：\(title)", at: 0)
        persist()
    }
}

// MARK: - Initial Seed Data

extension ShowcaseWorkspace {
    static func initialSeed() -> ShowcaseWorkspace {
        let now = Date()
        return ShowcaseWorkspace(
            profiles: [
                ShowcaseAccountProfile(
                    platform: .wechat,
                    nickname: "（待填干净简短昵称）",
                    bio: "克制留白，不写鸡汤与广告语",
                    toneNotes: "私域承接页：不追求高频，只求点进来每一条都加分。"
                ),
                ShowcaseAccountProfile(
                    platform: .xiaohongshu,
                    nickname: "（待填）",
                    bio: "城市漫游 / 空间与咖啡切片",
                    toneNotes: "静态图文为主，主打低饱和审美质感，留轻松互动钩子。"
                ),
                ShowcaseAccountProfile(
                    platform: .douyin,
                    nickname: "（待填）",
                    bio: "记录日常光影与夜晚兜风",
                    toneNotes: "动态片段 + 精准 BGM 卡点，扩大同城自然触达。"
                )
            ],
            posts: [
                ShowcasePost(
                    id: "post-seed-1",
                    platform: .xiaohongshu,
                    contentType: .scenery,
                    status: .published,
                    title: "雨后独坐手冲咖啡一角",
                    caption: "找了一家藏在老街里的静谧店，窗边光线刚好落在杯沿。",
                    singleSignal: "单人手冲 · 享受独处",
                    availabilityHook: "这家的特调意外比美式更好喝，有没有同城推荐？",
                    retouchNotes: "降饱和 -12，暖色调 +6，暗部微提",
                    isMaskedConfirmed: true,
                    isRetouchedConfirmed: true,
                    isNonCommercialConfirmed: true,
                    dmCount: 2,
                    photoFilename: nil,
                    createdAt: now.addingTimeInterval(-86400 * 5),
                    publishedAt: now.addingTimeInterval(-86400 * 5)
                ),
                ShowcasePost(
                    id: "post-seed-2",
                    platform: .wechat,
                    contentType: .scenery,
                    status: .published,
                    title: "周末美术馆光影空镜",
                    caption: "建筑线条和下午四点的自然光比展品本身还耐看。",
                    singleSignal: "一个人看展",
                    availabilityHook: "展期只剩两周，工作日人少很多。",
                    retouchNotes: "黑白/低饱和灰调统一",
                    isMaskedConfirmed: true,
                    isRetouchedConfirmed: true,
                    isNonCommercialConfirmed: true,
                    dmCount: 0,
                    photoFilename: nil,
                    createdAt: now.addingTimeInterval(-86400 * 3),
                    publishedAt: now.addingTimeInterval(-86400 * 3)
                ),
                ShowcasePost(
                    id: "post-seed-3",
                    platform: .douyin,
                    contentType: .scenery,
                    status: .published,
                    title: "深夜江边兜风与城市灯火",
                    caption: "下班后绕远路吹吹风，刚好放完一整首喜欢的歌。",
                    singleSignal: "深夜独自开车",
                    availabilityHook: "这条江滨路晚上十点后特别安静。",
                    retouchNotes: "冷暖对比，高光压暗防溢出",
                    isMaskedConfirmed: true,
                    isRetouchedConfirmed: true,
                    isNonCommercialConfirmed: true,
                    dmCount: 1,
                    photoFilename: nil,
                    createdAt: now.addingTimeInterval(-86400 * 2),
                    publishedAt: now.addingTimeInterval(-86400 * 2)
                ),
                ShowcasePost(
                    id: "post-seed-4",
                    platform: .wechat,
                    contentType: .scenery,
                    status: .published,
                    title: "居家书桌与暖光台灯",
                    caption: "把桌面线缆藏干净以后，晚上看书舒服很多。",
                    singleSignal: "居家独处一角",
                    availabilityHook: "最近在读一本很有意思的设计书。",
                    retouchNotes: "暖白基调统一",
                    isMaskedConfirmed: true,
                    isRetouchedConfirmed: true,
                    isNonCommercialConfirmed: true,
                    dmCount: 0,
                    photoFilename: nil,
                    createdAt: now.addingTimeInterval(-86400 * 1),
                    publishedAt: now.addingTimeInterval(-86400 * 1)
                ),
                ShowcasePost(
                    id: "post-seed-5",
                    platform: .xiaohongshu,
                    contentType: .portrait,
                    status: .published,
                    title: "看展侧影 · 口罩氛围出镜",
                    caption: "穿了新搭的春秋外套，顺手让玻璃反光留了一张。",
                    singleSignal: "自然生活切片",
                    availabilityHook: "这套垂感裤子走一整天居然不累。",
                    retouchNotes: "半脸口罩遮挡 + AI 柔化背景杂物",
                    isMaskedConfirmed: true,
                    isRetouchedConfirmed: true,
                    isNonCommercialConfirmed: true,
                    dmCount: 3,
                    photoFilename: nil,
                    createdAt: now.addingTimeInterval(-3600 * 12),
                    publishedAt: now.addingTimeInterval(-3600 * 12)
                )
            ],
            copies: [
                ShowcaseCopyItem(
                    id: "copy-1",
                    category: .hook,
                    platformNote: "小红书 / 微信",
                    text: "这家店的环境 90 分，但有一款招牌意外踩雷，下次换豆子再试。",
                    usageCount: 2
                ),
                ShowcaseCopyItem(
                    id: "copy-2",
                    category: .singleSignal,
                    platformNote: "通用",
                    text: "周六下午把手机调静音，一个人看完展再慢慢走回家。",
                    usageCount: 1
                ),
                ShowcaseCopyItem(
                    id: "copy-3",
                    category: .mood,
                    platformNote: "抖音 / 微信",
                    text: "比起热闹，更喜欢城市刚暗下来那半小时的安静。",
                    usageCount: 1
                )
            ],
            music: [
                ShowcaseMusicItem(
                    id: "music-1",
                    title: "Night Drive (Ambient Edit)",
                    artist: "Lo-Fi / 城市松弛",
                    platform: .douyin,
                    moodTag: "深夜兜风",
                    beatDropNote: "0:24 鼓点进入时切高架桥夜景空镜",
                    usageCount: 2
                ),
                ShowcaseMusicItem(
                    id: "music-2",
                    title: "Sunday Pour Over",
                    artist: "Jazz Piano",
                    platform: .xiaohongshu,
                    moodTag: "咖啡慢调",
                    beatDropNote: "0:12 钢琴柔入，配手冲水流特写",
                    usageCount: 1
                )
            ],
            experiences: [
                ExperienceIdea(
                    id: "exp-1",
                    title: "去一家没去过的独立手冲咖啡馆坐一小时",
                    category: .cafe,
                    location: "老城区 / 社区安静街角",
                    shootingTip: "拍窗边斜射光 + 单人杯具与书本留白，不拍杂乱菜单。",
                    hookTip: "顺手点评一款豆子风味，留一个轻松讨论缺口。",
                    isCompleted: false,
                    completedAt: nil,
                    feelingNote: "",
                    photoFilename: nil,
                    convertedPostID: nil
                ),
                ExperienceIdea(
                    id: "exp-2",
                    title: "工作日傍晚去美术馆看一场建筑或摄影展",
                    category: .exhibition,
                    location: "城市美术馆 / 小众画廊",
                    shootingTip: "用极简建筑线条做构图，可留一张远处半脸/背影氛围照。",
                    hookTip: "分享一张最打动自己的展品细节和一句真实感受。",
                    isCompleted: false,
                    completedAt: nil,
                    feelingNote: "",
                    photoFilename: nil,
                    convertedPostID: nil
                ),
                ExperienceIdea(
                    id: "exp-3",
                    title: "晚饭后江边慢跑或散步 40 分钟",
                    category: .sport,
                    location: "江滨步道 / 城市公园",
                    shootingTip: "拍日落蓝调时刻的江面或跑鞋局部，传递自律松弛感。",
                    hookTip: "记录今天配速或路边偶遇的一只猫。",
                    isCompleted: false,
                    completedAt: nil,
                    feelingNote: "",
                    photoFilename: nil,
                    convertedPostID: nil
                ),
                ExperienceIdea(
                    id: "exp-4",
                    title: "深夜独自兜风去山顶或江边吹风",
                    category: .nightCity,
                    location: "城市观景台 / 滨江路",
                    shootingTip: "车窗外流动灯火 + 仪表盘微光，极低饱和度。",
                    hookTip: "配一首私藏 BGM，问问大家深夜开车爱听什么。",
                    isCompleted: false,
                    completedAt: nil,
                    feelingNote: "",
                    photoFilename: nil,
                    convertedPostID: nil
                ),
                ExperienceIdea(
                    id: "exp-5",
                    title: "在家亲手做一顿精致简餐并整理灯光角落",
                    category: .soloHome,
                    location: "我的家",
                    shootingTip: "暖白餐桌 + 3000K 间接灯光，克制摆盘不刻意。",
                    hookTip: "记录一道刚解锁的快手菜，自然流露生活掌控感。",
                    isCompleted: false,
                    completedAt: nil,
                    feelingNote: "",
                    photoFilename: nil,
                    convertedPostID: nil
                )
            ],
            rewardGoal: ExperienceRewardGoal(
                targetCount: 3,
                rewardTitle: "解锁心愿清单里的一件好物 / 吃一顿高品质日料",
                redeemedCount: 0,
                redeemedHistory: []
            )
        )
    }
}
