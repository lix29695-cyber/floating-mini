import Foundation

// 个人中心数据：观看历史、收藏、追番、播放进度记忆。全部持久化到 UserDefaults。
final class UserStore {
    static let shared = UserStore()

    struct HistoryItem: Codable, Equatable {
        var animeId: String
        var title: String
        var coverURL: String
        var episodeId: String
        var episodeTitle: String
        var updatedAt: String
        var progress: Double      // 上次播放秒数
        var duration: Double
    }

    private(set) var history: [HistoryItem] {
        didSet { Storage.shared.save(history, key: Storage.Key.history); notify() }
    }
    private(set) var favorites: [String] {
        didSet { Storage.shared.save(favorites, key: Storage.Key.favorites); notify() }
    }
    private(set) var followed: [String] {
        didSet { Storage.shared.save(followed, key: Storage.Key.followed); notify() }
    }
    private var progress: [String: Double]

    private init() {
        history = Storage.shared.load([HistoryItem].self, key: Storage.Key.history) ?? []
        favorites = Storage.shared.load([String].self, key: Storage.Key.favorites) ?? []
        followed = Storage.shared.load([String].self, key: Storage.Key.followed) ?? []
        progress = Storage.shared.load([String: Double].self, key: Storage.Key.progress) ?? [:]
    }
    private func notify() { NotificationCenter.default.post(name: .axDataChanged, object: nil) }

    static func key(_ animeId: String, _ episodeId: String) -> String { animeId + "|" + episodeId }

    func savedProgress(animeId: String, episodeId: String) -> Double {
        progress[UserStore.key(animeId, episodeId)] ?? 0
    }
    func setProgress(animeId: String, episodeId: String, seconds: Double) {
        progress[UserStore.key(animeId, episodeId)] = seconds
        Storage.shared.save(progress, key: Storage.Key.progress)
    }

    func record(anime: Anime, episode: AXEpisode, seconds: Double, duration: Double) {
        let item = HistoryItem(animeId: anime.id, title: anime.title, coverURL: anime.coverURL,
                               episodeId: episode.id, episodeTitle: episode.title,
                               updatedAt: ax_now(), progress: seconds, duration: duration)
        history.removeAll { $0.animeId == anime.id && $0.episodeId == episode.id }
        history.insert(item, at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
        setProgress(animeId: anime.id, episodeId: episode.id, seconds: seconds)
    }

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }
    func toggleFavorite(_ id: String) {
        if let i = favorites.firstIndex(of: id) { favorites.remove(at: i) } else { favorites.append(id) }
    }
    func isFollowed(_ id: String) -> Bool { followed.contains(id) }
    func toggleFollowed(_ id: String) {
        if let i = followed.firstIndex(of: id) { followed.remove(at: i) } else { followed.append(id) }
    }
    func clearHistory() { history = []; progress = [:]; Storage.shared.save(progress, key: Storage.Key.progress) }
}
