import Foundation

// 统一持久化层。
// 注意：巨魔 entitlements 含 com.apple.private.security.no-container，App 无独立数据容器，
// 文件系统路径不可靠；因此全部结构化数据用 UserDefaults + Codable(JSON Data) 持久化，最稳。
final class Storage {
    static let shared = Storage()
    private let ud = UserDefaults.standard
    private init() {}

    enum Key {
        static let library      = "ax.library.v1"        // 本地录入/导入的 CMS 库
        static let sources      = "ax.sources.v1"        // 内容源配置
        static let remoteCache  = "ax.remotecache.v1"    // 远程源抓取结果缓存
        static let history      = "ax.history.v1"
        static let favorites    = "ax.favorites.v1"
        static let followed     = "ax.followed.v1"
        static let progress     = "ax.progress.v1"       // episodeKey -> 秒
        static let playback     = "ax.playback.v1"       // 播放源管理模块（providers + bindings）
    }

    func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let d = ud.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    func save<T: Encodable>(_ value: T, key: String) {
        if let d = try? JSONEncoder().encode(value) {
            ud.set(d, forKey: key)
            ud.synchronize()
        }
    }
    func remove(_ key: String) { ud.removeObject(forKey: key); ud.synchronize() }
}
