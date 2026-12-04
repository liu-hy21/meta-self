import Foundation
import MetaSelfCore

enum MusicChecks {
    static func run() throws {
        let tracks = ["玻璃海", "一盏灯", "走到天亮"].map {
            MusicTrack(id: UUID(), title: $0, artist: nil, duration: 120, fileExtension: "m4a")
        }
        var library = MusicLibrary()
        for track in tracks { library.add(track) }

        let playlist = try library.createPlaylist(named: " 深夜散步 ", trackIDs: [tracks[2].id, tracks[0].id, tracks[2].id])
        let restored = try JSONDecoder().decode(MusicLibrary.self, from: JSONEncoder().encode(library))
        try expect(restored.playlists.first?.name == "深夜散步", "歌单需保留自定义名称")
        try expect(restored.tracks(in: playlist).map(\.title) == ["走到天亮", "玻璃海"], "歌单需保留选择顺序且不重复收录")
        try expect(restored.tracks.count == 3, "建歌单不能复制曲库文件记录")
        do {
            _ = try library.createPlaylist(named: " ", trackIDs: [tracks[0].id])
            throw Failure(message: "空白歌单名应被拒绝")
        } catch MusicLibrary.PlaylistError.emptyName {}
        do {
            _ = try library.createPlaylist(named: "空歌单", trackIDs: [UUID()])
            throw Failure(message: "没有已导入歌曲的歌单应被拒绝")
        } catch MusicLibrary.PlaylistError.noTracks {}

        let ids = tracks.map(\.id)
        var queue = MusicQueue(trackIDs: ids, startingAt: ids[0], mode: .sequential)
        try expect(queue.advance() == ids[1], "顺序模式需按列表下一首播放")
        queue.changeMode(to: .repeatOne)
        try expect(queue.advance(afterFinishing: true) == ids[1], "单曲循环需在自然结束时重播当前歌曲")
        try expect(queue.advance() == ids[2], "开启单曲循环时仍可手动切歌")
        try expect(queue.advance() == nil && queue.retreat() == ids[1], "走到队尾不应跳回第一首")
        queue.changeMode(to: .shuffle)
        let shuffledFirst = queue.advance()
        let shuffledSecond = queue.advance()
        try expect(Set([shuffledFirst, shuffledSecond].compactMap { $0 }) == Set([ids[0], ids[2]]), "随机应从剩余歌曲中各播放一次")
        try expect(queue.advance(afterFinishing: true) == nil, "随机队列用完应停止")
        queue.changeMode(to: .sequential)
        try expect(queue.current == shuffledSecond, "切回顺序播放时当前歌曲不应改变")
        try expect(MusicPlaybackMode.sequential.next == .shuffle && MusicPlaybackMode.shuffle.next == .repeatOne
                   && MusicPlaybackMode.repeatOne.next == .sequential, "同一按钮应循环切换三种模式")
        print("Music checks passed: playlist persistence, selection order, playback modes and queue navigation.")
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        guard condition else { throw Failure(message: message) }
    }

    private struct Failure: Error { let message: String }
}
