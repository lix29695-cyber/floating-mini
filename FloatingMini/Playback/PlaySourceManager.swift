import Foundation

// ============================================================================
// 播放源管理模块（独立）
//
// 职责：管多个播放源 Provider、管 (animeId, episodeId) -> [PlayURL] 绑定、
// 聚合解析、失效检测、导入导出。CMS 与 AVPlayer 都不需要知道它的内部实现。
//
// 这是「真实动漫资料 ↔ 真实剧集 ↔ 真实播放地址」三者关联的核心：
// 绑定以 animeId/episodeId 为键独立持久化，因此来自 AniList/Kitsu CDN 契约的
// 番剧（不在 CMS 本地库）同样可以配置地址，且不依赖重新编译 IPA。
// ============================================================================

final class PlaySourceManager {
    static let shared = PlaySourceManager()

    private var store: PlaybackStore
    private let lock = NSLock()

    private init() {
        store = Storage.shared.load(PlaybackStore.self, key: Storage.Key.playback) ?? PlaybackStore()
        if store.providers.isEmpty { store.providers = Self.defaultProviders(); persist() }
        // 升级迁移：确保「用户自定义地址」源始终存在且不可删除
        if !store.providers.contains(where: { $0.kind == "custom" }) {
            store.providers.insert(Self.customProvider(), at: 0); persist()
        }
    }

    static func customProvider() -> PlaySourceProviderConfig {
        PlaySourceProviderConfig(id: "custom", name: "我的自定义地址", kind: "custom",
                                 enabled: true, priority: 100,
                                 lastStatus: "可用", lastChecked: ax_now(),
                                 note: "手动配置的 m3u8 / MP4，按番剧与剧集绑定")
    }

    static func defaultProviders() -> [PlaySourceProviderConfig] {
        [
            customProvider(),
            PlaySourceProviderConfig(id: "subscription-template", name: "授权订阅源（示例·待配置）",
                                     kind: "subscription", baseURL: "", enabled: false, priority: 60,
                                     note: "填入你有权使用的 playback.json 契约地址；格式见 README「播放源订阅契约」"),
            PlaySourceProviderConfig(id: "platform-template", name: "正版平台授权接口（预留·待授权）",
                                     kind: "platform", baseURL: "", enabled: false, priority: 50,
                                     authorization: PlatformAuthorization(scheme: "oauth2"),
                                     note: "预留 Partner API / OAuth2 / 签名播放 URL 接入；需先取得平台商业授权")
        ]
    }

    private func persist() {
        Storage.shared.save(store, key: Storage.Key.playback)
        NotificationCenter.default.post(name: .axPlaybackChanged, object: nil)
    }

    // MARK: - Provider 管理（要求 2、3、8）
    func providers() -> [PlaySourceProviderConfig] {
        store.providers.sorted { $0.priority > $1.priority }
    }
    func activeProviders() -> [PlaySourceProviderConfig] {
        providers().filter { $0.enabled }
    }
    func upsertProvider(_ c: PlaySourceProviderConfig) {
        if let i = store.providers.firstIndex(where: { $0.id == c.id }) { store.providers[i] = c }
        else { store.providers.append(c) }
        persist()
    }
    func deleteProvider(id: String) {
        guard id != "custom" else { return }
        store.providers.removeAll { $0.id == id }
        persist()
    }
    func toggleProvider(id: String) {
        if let i = store.providers.firstIndex(where: { $0.id == id }) {
            store.providers[i].enabled.toggle(); persist()
        }
    }
    func setProviderStatus(id: String, status: String, note: String, latency: Int) {
        if let i = store.providers.firstIndex(where: { $0.id == id }) {
            store.providers[i].lastStatus = status
            store.providers[i].lastChecked = ax_now()
            store.providers[i].latencyMs = latency
            store.providers[i].note = note.isEmpty ? store.providers[i].note : note
            persist()
        }
    }
    func buildProviders() -> [PlaySourceProviding] {
        activeProviders().compactMap { c -> PlaySourceProviding? in
            switch c.kind {
            case "custom": return CustomBindingProvider(config: c, bindings: { [weak self] in self?.store.bindings ?? [] })
            case "subscription": return SubscriptionProvider(config: c)
            case "platform": return AuthoredPlatformProvider(config: c)
            default: return nil
            }
        }
    }

    // MARK: - 绑定管理（要求 4、5、6）
    func bindings() -> [PlaybackBinding] { store.bindings }
    func binding(animeId: String, episodeId: String) -> PlaybackBinding? {
        store.bindings.first { $0.animeId == animeId && $0.episodeId == episodeId }
    }
    func upsertBinding(_ b: PlaybackBinding) {
        var v = b
        v.id = PlaybackBinding.key(animeId: v.animeId, episodeId: v.episodeId)
        v.updatedAt = ax_now()
        if let i = store.bindings.firstIndex(where: { $0.animeId == v.animeId && $0.episodeId == v.episodeId }) {
            store.bindings[i] = v
        } else { store.bindings.append(v) }
        persist()
    }
    /// 给某部动漫的某一集添加/更新一条备用线路
    func upsertSource(anime: Anime, episode: AXEpisode, _ p: PlayURL) {
        var b = binding(animeId: anime.id, episodeId: episode.id)
            ?? PlaybackBinding(animeId: anime.id, episodeId: episode.id,
                               animeTitle: anime.title, episodeTitle: episode.title,
                               providerId: "custom")
        if let i = b.sources.firstIndex(where: { $0.id == p.id }) { b.sources[i] = p }
        else { b.sources.append(p) }
        upsertBinding(b)
    }
    func deleteSource(animeId: String, episodeId: String, playId: String) {
        guard var b = binding(animeId: animeId, episodeId: episodeId) else { return }
        b.sources.removeAll { $0.id == playId }
        upsertBinding(b)
    }
    func deleteBinding(animeId: String, episodeId: String) {
        store.bindings.removeAll { $0.animeId == animeId && $0.episodeId == episodeId }
        persist()
    }
    func allSources() -> [PlayURL] { store.bindings.flatMap { $0.sources } }

    // MARK: - 聚合解析：剧集 → 有序的 [PlayURL]（供 AVPlayer 使用）
    /// 合并「用户自定义绑定 + 各授权订阅/平台接口」给出的地址，按 Provider 优先级排序并按 URL 去重。
    /// 无地址时返回明确的 PlaybackError，不会静默失败。
    func resolve(animeId: String, episodeId: String,
                 completion: @escaping (Result<[PlayURL], PlaybackError>) -> Void) {
        let providers = buildProviders()
        var collected: [(Int, String, [PlayURL])] = []
        var errors: [PlaybackError] = []
        let group = DispatchGroup()
        let lk = NSLock()

        for p in providers {
            group.enter()
            p.load { result in
                switch result {
                case .success(let items):
                    let hits = items.filter { $0.animeId == animeId && $0.episodeId == episodeId }
                        .flatMap { $0.sources }
                    lk.lock()
                    collected.append((p.config.priority, p.config.name, hits))
                    lk.unlock()
                case .failure(let e):
                    lk.lock(); errors.append(e); lk.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let sorted = collected.sorted { $0.0 > $1.0 }
            var seen = Set<String>()
            var out: [PlayURL] = []
            for (_, name, list) in sorted {
                for var u in list {
                    let t = u.url.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty, !seen.contains(t) else { continue }
                    seen.insert(t)
                    u.url = t
                    if u.name.isEmpty { u.name = name }
                    out.append(u)
                }
            }
            if !out.isEmpty { completion(.success(out)); return }

            // 无可用地址：优先报告授权类问题，否则明确提示"未配置"
            if let auth = errors.first(where: {
                if case .unauthorized = $0 { return true }
                if case .licenseRequired = $0 { return true }
                return false
            }) { completion(.failure(auth)); return }
            if let first = errors.first, case .providerFailed(let n, let m) = first {
                completion(.failure(.providerFailed(n, m))); return
            }
            completion(.failure(.notConfigured))
        }
    }

    // MARK: - 检测（要求 3、7）
    func checkAllProviders(progress: @escaping (Int, Int, String) -> Void,
                           done: @escaping () -> Void) {
        let list = providers()
        let group = DispatchGroup()
        for (i, c) in list.enumerated() {
            group.enter()
            let p: PlaySourceProviding
            switch c.kind {
            case "custom": p = CustomBindingProvider(config: c, bindings: { [weak self] in self?.store.bindings ?? [] })
            case "subscription": p = SubscriptionProvider(config: c)
            case "platform": p = AuthoredPlatformProvider(config: c)
            default: group.leave(); continue
            }
            p.check { [weak self] ok, ms, note in
                DispatchQueue.main.async {
                    self?.setProviderStatus(id: c.id, status: ok ? "可用" : (c.enabled ? "失效" : "未启用"),
                                            note: note, latency: ms)
                    progress(i + 1, list.count, "\(c.name)：\(ok ? "可用" : "失效") · \(note)")
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { done() }
    }

    /// 检测所有自定义绑定地址，返回结构化结果
    func checkAllSources(done: @escaping ([(PlayURL, Bool, Int, String)]) -> Void) {
        PlaySourceResolver.shared.detectAll(allSources(), done: done)
    }

    // MARK: - 导入 / 导出
    /// 导入标准 playback.json 契约：把 items 合并进绑定库（真实写入，可立即播放）
    func importFeedJSON(_ text: String) -> Result<Int, Error> {
        guard let d = text.data(using: .utf8) else { return .failure(AXError.decode("非 UTF-8")) }
        do {
            let feed = try JSONDecoder().decode(PlaybackFeed.self, from: d)
            var n = 0
            for item in feed.items where !item.animeId.isEmpty && !item.episodeId.isEmpty && !item.sources.isEmpty {
                var b = binding(animeId: item.animeId, episodeId: item.episodeId)
                    ?? PlaybackBinding(animeId: item.animeId, episodeId: item.episodeId,
                                       providerId: feed.providerId.isEmpty ? "import" : feed.providerId)
                var seen = Set(b.sources.map { $0.url })
                for s in item.sources where !s.url.isEmpty && !seen.contains(s.url) {
                    b.sources.append(s); seen.insert(s.url); n += 1
                }
                upsertBinding(b)
            }
            return .success(n)
        } catch { return .failure(AXError.decode(error.localizedDescription)) }
    }

    /// 导出为可再导入的标准 playback.json 契约
    func exportFeedJSON() -> String {
        let feed = PlaybackFeed(version: "1.0", updatedAt: ax_now(), providerId: "custom",
                                note: "用户自行配置、且有权使用的播放地址绑定导出",
                                items: store.bindings.map {
                                    PlaybackFeedItem(animeId: $0.animeId, episodeId: $0.episodeId, sources: $0.sources)
                                })
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(feed), let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    func exportProvidersJSON() -> String {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(store.providers), let s = String(data: d, encoding: .utf8) else { return "[]" }
        return s
    }

    // MARK: - 连通性自检样本（明确标注：不是动漫内容，不与任何剧集关联）
    /// 仅用于验证 AVPlayer 解码链路是否正常；不出现在首页/分类/搜索/排行/详情，
    /// 也不会被关联到任何真实动漫剧集，避免"测试视频冒充动漫"。
    static func selfCheckSamples() -> [PlayURL] {
        [
            PlayURL(name: "自检样本 · Apple 官方 HLS 测试流（非动漫）",
                    url: "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8",
                    type: "hls", quality: "链路自检"),
            PlayURL(name: "自检样本 · Mux 公开 HLS 测试频道（非动漫）",
                    url: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8",
                    type: "hls", quality: "链路自检")
        ]
    }
}
