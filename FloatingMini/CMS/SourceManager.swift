import Foundation

// 内容源管理：运行时增删改、启停切换、优先级、失效检测、持久化。
// 所有配置存于 UserDefaults，添加/修改内容源无需重新编译 IPA。
final class SourceManager {
    static let shared = SourceManager()

    private(set) var sources: [SourceConfig] {
        didSet { persist() }
    }
    private init() {
        if let saved = Storage.shared.load([SourceConfig].self, key: Storage.Key.sources), !saved.isEmpty {
            sources = saved
        } else {
            sources = [LocalContentSource.defaultConfig()]
        }
        // 内置合法示范源是兜底锚点，始终保留且不可删除
        if !sources.contains(where: { $0.id == LocalContentSource.sourceId }) {
            sources.insert(LocalContentSource.defaultConfig(), at: 0)
        }
        persist()
    }

    private func persist() { Storage.shared.save(sources, key: Storage.Key.sources) }

    var activeConfigs: [SourceConfig] {
        sources.filter { $0.enabled }.sorted { $0.priority > $1.priority }
    }

    func add(name: String, kind: String, baseURL: String, apiKey: String, priority: Int) {
        sources.append(SourceConfig(name: name, kind: kind, baseURL: baseURL,
                                    apiKey: apiKey, enabled: true, priority: priority))
    }
    func update(_ c: SourceConfig) {
        if let i = sources.firstIndex(where: { $0.id == c.id }) { sources[i] = c }
    }
    func remove(id: String) {
        guard id != LocalContentSource.sourceId else { return }
        sources.removeAll { $0.id == id }
        // 同时清理该源的远程缓存
        var cache = Storage.shared.load(RemoteCache.self, key: Storage.Key.remoteCache) ?? RemoteCache()
        cache.entries.removeAll { $0.sourceId == id }
        Storage.shared.save(cache, key: Storage.Key.remoteCache)
    }
    func toggle(id: String) {
        if let i = sources.firstIndex(where: { $0.id == id }) {
            sources[i].enabled.toggle()
        }
    }
    func setStatus(id: String, status: String, note: String, latency: Int) {
        if let i = sources.firstIndex(where: { $0.id == id }) {
            sources[i].lastStatus = status
            sources[i].lastChecked = ax_now()
            sources[i].latencyMs = latency
            persist()
        }
    }

    // 依据配置生成可插拔实例（供 CMSProvider 聚合）
    func buildSources() -> [ContentSource] {
        activeConfigs.compactMap { c -> ContentSource? in
            switch c.kind {
            case "builtin": return LocalContentSource(config: c)
            case "remote":  return RemoteContentSource(config: c)
            default:        return nil   // "local" 由 CMSProvider 直接读本地库
            }
        }
    }

    // 一键失效检测：逐个真实发起网络请求，回主线程回调进度与完成。
    func checkAll(progress: @escaping (Int, Int, String) -> Void,
                  done: @escaping () -> Void) {
        let list = sources
        let total = list.count
        let group = DispatchGroup()
        var idx = 0
        for c in list {
            group.enter()
            idx += 1
            let current = idx
            let src: ContentSource? = c.kind == "builtin" ? LocalContentSource(config: c)
                : (c.kind == "remote" ? RemoteContentSource(config: c) : nil)
            if let src = src {
                src.check { ok, ms, note in
                    DispatchQueue.main.async {
                        self.setStatus(id: c.id, status: ok ? "可用" : "失效", note: note, latency: ms)
                        progress(current, total, "\(c.name)：\(ok ? "可用" : "失效") \(note)")
                        group.leave()
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.setStatus(id: c.id, status: "可用", note: "本地录入库", latency: 0)
                    progress(current, total, "\(c.name)：本地库")
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { done() }
    }
}
