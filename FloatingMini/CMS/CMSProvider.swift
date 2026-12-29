import Foundation

extension Notification.Name {
    static let axDataChanged = Notification.Name("ax.cms.data.changed")
}

// CMS 内容系统 · 聚合层。
// 把「内置合法示范源 + 本地录入/导入库 + 各远程源缓存」合并成统一内容库，
// 对外提供分类、搜索、热门、最新、排行榜，以及后台管理所需的增删改 / 批量更新 / 导出。
// UI 层只依赖本类，不直接接触任何具体源实现 —— 模块边界清晰。
final class CMSProvider {
    static let shared = CMSProvider()

    private var library: LocalLibrary
    private var remoteCache: RemoteCache
    private var merged: [Anime] = []
    private var mergedCategories: [AXCategory] = []

    private init() {
        library = Storage.shared.load(LocalLibrary.self, key: Storage.Key.library) ?? LocalLibrary()
        remoteCache = Storage.shared.load(RemoteCache.self, key: Storage.Key.remoteCache) ?? RemoteCache()
        rebuild()
    }

    private func persistLibrary() {
        Storage.shared.save(library, key: Storage.Key.library)
        rebuild()
        NotificationCenter.default.post(name: .axDataChanged, object: nil)
    }
    private func persistCache() {
        Storage.shared.save(remoteCache, key: Storage.Key.remoteCache)
        rebuild()
        NotificationCenter.default.post(name: .axDataChanged, object: nil)
    }

    private func rebuild() {
        var cats: [AXCategory] = LocalContentSource.defaultCategories()
        // 内置可播影片是真实存在的公开授权影片 / 官方测试流，仅用于验证 AVPlayer 全链路。
        // 归一化其评分/热度/更新时间，避免这些"线路演示"条目混入动漫排行榜/热门/最新排序。
        var list: [Anime] = LocalContentSource.makePayload().animes.map { a in
            var v = a; v.score = 0; v.hot = 0; v.updatedAt = ""; return v
        }
        cats += library.categories
        list += library.animes
        for e in remoteCache.entries {
            cats += e.payload.categories
            list += e.payload.animes
        }
        var seenCat = Set<String>()
        mergedCategories = cats.filter { seenCat.insert($0.name).inserted }
        var seen = Set<String>()
        merged = list.filter { seen.insert($0.id).inserted }
    }

    // MARK: - 查询
    func allAnimes() -> [Anime] { merged }
    func categories() -> [AXCategory] { mergedCategories }
    func anime(id: String) -> Anime? { merged.first { $0.id == id } }

    func search(_ q: String) -> [Anime] {
        let k = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !k.isEmpty else { return [] }
        return merged.filter {
            $0.title.lowercased().contains(k) || $0.subtitle.lowercased().contains(k) ||
            $0.summary.lowercased().contains(k) || $0.tags.contains(where: { $0.lowercased().contains(k) }) ||
            $0.categories.contains(where: { $0.lowercased().contains(k) })
        }
    }
    func byCategory(_ name: String) -> [Anime] {
        merged.filter { $0.categories.contains(name) || $0.area == name }
    }
    func hot() -> [Anime] { merged.sorted { $0.hot > $1.hot } }
    func latest() -> [Anime] { merged.sorted { $0.updatedAt > $1.updatedAt } }
    func ranked() -> [Anime] { merged.sorted { $0.score > $1.score } }

    // MARK: - 批量更新：从所有启用的远程源重新抓取（真实网络请求）
    func refresh(_ done: @escaping (Int, [String]) -> Void) {
        let list = SourceManager.shared.buildSources()
        let group = DispatchGroup()
        var logs: [String] = []
        var success = 0
        let lock = NSLock()
        for src in list {
            group.enter()
            src.fetchCatalog { result in
                switch result {
                case .success(let payload):
                    DispatchQueue.main.async {
                        if src.config.kind != "builtin" {
                            self.remoteCache.entries.removeAll { $0.sourceId == src.config.id }
                            self.remoteCache.entries.append(RemoteEntry(sourceId: src.config.id, payload: payload))
                            self.persistCache()
                        }
                        SourceManager.shared.setStatus(id: src.config.id, status: "可用",
                                                       note: "拉取成功", latency: 0)
                        lock.lock(); success += 1; logs.append("✅ \(src.config.name)：\(payload.animes.count) 部"); lock.unlock()
                        group.leave()
                    }
                case .failure(let e):
                    DispatchQueue.main.async {
                        SourceManager.shared.setStatus(id: src.config.id, status: "失效",
                                                       note: e.localizedDescription, latency: 0)
                        lock.lock(); logs.append("❌ \(src.config.name)：\(e.localizedDescription)"); lock.unlock()
                        group.leave()
                    }
                }
            }
        }
        group.notify(queue: .main) { done(success, logs) }
    }

    // MARK: - 后台管理：分类
    func upsertCategory(_ c: AXCategory) {
        if let i = library.categories.firstIndex(where: { $0.id == c.id }) { library.categories[i] = c }
        else { library.categories.append(c) }
        persistLibrary()
    }
    func deleteCategory(id: String) { library.categories.removeAll { $0.id == id }; persistLibrary() }

    // MARK: - 后台管理：动漫
    func upsertAnime(_ a: Anime) {
        var v = a
        if v.sourceId.isEmpty { v.sourceId = "local" }
        if let i = library.animes.firstIndex(where: { $0.id == v.id }) { library.animes[i] = v }
        else { library.animes.append(v) }
        persistLibrary()
    }
    func deleteAnime(id: String) { library.animes.removeAll { $0.id == id }; persistLibrary() }

    // MARK: - 后台管理：剧集
    func upsertEpisode(animeId: String, _ ep: AXEpisode) {
        guard let ai = library.animes.firstIndex(where: { $0.id == animeId }) else {
            // 内置/远程条目不可直接改，复制一份到本地库后再编辑
            if let base = anime(id: animeId) {
                var copy = base; copy.sourceId = "local"
                if let ei = copy.episodes.firstIndex(where: { $0.id == ep.id }) { copy.episodes[ei] = ep }
                else { copy.episodes.append(ep) }
                library.animes.append(copy); persistLibrary()
            }
            return
        }
        if let ei = library.animes[ai].episodes.firstIndex(where: { $0.id == ep.id }) {
            library.animes[ai].episodes[ei] = ep
        } else { library.animes[ai].episodes.append(ep) }
        library.animes[ai].episodes.sort { $0.index < $1.index }
        persistLibrary()
    }
    func deleteEpisode(animeId: String, epId: String) {
        guard let ai = library.animes.firstIndex(where: { $0.id == animeId }) else { return }
        library.animes[ai].episodes.removeAll { $0.id == epId }
        persistLibrary()
    }

    // MARK: - 后台管理：播放地址
    func upsertPlayURL(animeId: String, epId: String, _ p: PlayURL) {
        guard let ai = library.animes.firstIndex(where: { $0.id == animeId }),
              let ei = library.animes[ai].episodes.firstIndex(where: { $0.id == epId }) else { return }
        if let pi = library.animes[ai].episodes[ei].sources.firstIndex(where: { $0.id == p.id }) {
            library.animes[ai].episodes[ei].sources[pi] = p
        } else { library.animes[ai].episodes[ei].sources.append(p) }
        persistLibrary()
    }
    func deletePlayURL(animeId: String, epId: String, playId: String) {
        guard let ai = library.animes.firstIndex(where: { $0.id == animeId }),
              let ei = library.animes[ai].episodes.firstIndex(where: { $0.id == epId }) else { return }
        library.animes[ai].episodes[ei].sources.removeAll { $0.id == playId }
        persistLibrary()
    }

    // MARK: - 批量导入 / 导出（标准 JSON 契约）
    func importJSON(_ text: String) -> Result<Int, Error> {
        guard let data = text.data(using: .utf8) else { return .failure(AXError.decode("非 UTF-8")) }
        do {
            let payload = try JSONDecoder().decode(CatalogPayload.self, from: data)
            for c in payload.categories {
                if !library.categories.contains(where: { $0.name == c.name }) { library.categories.append(c) }
            }
            var added = 0
            for a in payload.animes {
                var v = a
                if v.sourceId.isEmpty { v.sourceId = "local" }
                if let i = library.animes.firstIndex(where: { $0.id == v.id }) { library.animes[i] = v }
                else { library.animes.append(v); added += 1 }
            }
            persistLibrary()
            return .success(payload.animes.count)
        } catch { return .failure(AXError.decode(error.localizedDescription)) }
    }
    func exportJSON() -> String {
        let payload = CatalogPayload(version: "1.0", updatedAt: ax_now(),
                                     categories: mergedCategories, animes: merged)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(payload), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    var localAnimes: [Anime] { library.animes }
    var localCategories: [AXCategory] { library.categories }
}
