import Foundation

// ============================================================================
// CMS 内容系统 · 真实动漫元数据 API 直连源 (AniList GraphQL)
//
// 公开、无需密钥的动漫元数据服务：https://graphql.anilist.co
// App 运行时直接发起 GraphQL POST，把真实响应映射成标准 CatalogPayload 契约，
// 交给 CMSProvider 聚合。仅取元数据（标题/封面/简介/分类/集数/评分/更新时间），
// 不含任何视频文件、采集站或 VIP 解析。
//
// 与 RemoteContentSource（读取静态契约 JSON）并存：
//   - RemoteContentSource：稳定 CDN 契约，可离线缓存、可批量扩充
//   - AniListContentSource：实时 API 直连，随时刷新到最新元数据
// ============================================================================
final class AniListContentSource: ContentSource {

    let config: SourceConfig
    private let endpoint = "https://graphql.anilist.co"

    init(config: SourceConfig) { self.config = config }

    // MARK: - GraphQL 响应模型（字段全部可选，服务端缺字段不会导致整源失败）
    private struct Resp: Decodable { let data: DataWrap? }
    private struct DataWrap: Decodable {
        let page: Page?
        enum CodingKeys: String, CodingKey { case page = "Page" }
    }
    private struct Page: Decodable { let media: [Media]? }
    private struct Title: Decodable { let romaji: String?; let english: String?; let native: String? }
    private struct Cover: Decodable { let large: String?; let extraLarge: String? }
    private struct StreamEp: Decodable { let title: String? }
    private struct Media: Decodable {
        let id: Int?
        let title: Title?
        let coverImage: Cover?
        let description: String?
        let genres: [String]?
        let episodes: Int?
        let averageScore: Int?
        let popularity: Int?
        let seasonYear: Int?
        let format: String?
        let status: String?
        let countryOfOrigin: String?
        let updatedAt: Int?
        let streamingEpisodes: [StreamEp]?
    }

    private static let genreCN: [String: String] = [
        "Action": "热血", "Adventure": "冒险", "Comedy": "搞笑", "Drama": "剧情",
        "Fantasy": "奇幻", "Horror": "惊悚", "Mahou Shoujo": "魔法少女",
        "Mecha": "机战", "Music": "音乐", "Mystery": "悬疑",
        "Psychological": "心理", "Romance": "恋爱", "Sci-Fi": "科幻",
        "Slice of Life": "日常", "Sports": "运动", "Supernatural": "神怪",
        "Thriller": "悬疑"
    ]
    private static let statusCN: [String: String] = [
        "FINISHED": "已完结", "RELEASING": "连载中", "NOT_YET_RELEASED": "即将开播",
        "CANCELLED": "已中止", "HIATUS": "暂停"
    ]

    static func defaultCategories() -> [AXCategory] {
        let names = ["日漫", "国漫", "热血", "冒险", "恋爱", "悬疑", "奇幻", "科幻",
                     "搞笑", "剧情", "日常", "运动", "机战", "音乐", "魔法少女", "海外"]
        return names.enumerated().map { AXCategory(id: "al-cat-\($0.offset)", name: $0.element) }
    }

    private func makeRequest(query: String, timeout: TimeInterval) -> URLRequest? {
        guard let url = URL(string: endpoint) else { return nil }
        guard let body = try? JSONSerialization.data(withJSONObject: ["query": query]) else { return nil }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        r.httpMethod = "POST"
        r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("AXAnime/2.0 (metadata)", forHTTPHeaderField: "User-Agent")
        return r
    }

    private func fields() -> String {
        return """
        id title { romaji english native } coverImage { large extraLarge }
        description(asHtml:false) genres episodes averageScore popularity
        seasonYear format status countryOfOrigin updatedAt
        streamingEpisodes { title }
        """
    }

    private func requestPage(sort: String, perPage: Int, timeout: TimeInterval,
                             completion: @escaping (Result<[Media], Error>) -> Void) {
        let q = "query { Page(page:1, perPage:\(perPage)) { media(type:ANIME, sort:\(sort), isAdult:false) { \(fields()) } } }"
        guard let req = makeRequest(query: q, timeout: timeout) else {
            completion(.failure(AXError.invalidURL)); return
        }
        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err = err { completion(.failure(err)); return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            guard (200...299).contains(code) else { completion(.failure(AXError.badResponse(code))); return }
            guard let data = data, !data.isEmpty else { completion(.failure(AXError.emptyData)); return }
            do {
                let r = try JSONDecoder().decode(Resp.self, from: data)
                completion(.success(r.data?.page?.media ?? []))
            } catch {
                completion(.failure(AXError.decode(error.localizedDescription)))
            }
        }.resume()
    }

    func fetchCatalog(_ completion: @escaping (Result<CatalogPayload, Error>) -> Void) {
        let sorts = ["TRENDING_DESC", "POPULARITY_DESC", "SCORE_DESC"]
        var all: [Media] = []
        var lastError: Error?
        let group = DispatchGroup()
        let lock = NSLock()
        for s in sorts {
            group.enter()
            requestPage(sort: s, perPage: 50, timeout: 25) { result in
                switch result {
                case .success(let m): lock.lock(); all.append(contentsOf: m); lock.unlock()
                case .failure(let e): lock.lock(); lastError = e; lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .global(qos: .userInitiated)) {
            let animes = AniListContentSource.convert(all, sourceId: self.config.id)
            if animes.isEmpty {
                completion(.failure(lastError ?? AXError.emptyData))
            } else {
                completion(.success(CatalogPayload(version: "2.0", updatedAt: ax_now(),
                                                   categories: AniListContentSource.defaultCategories(),
                                                   animes: animes)))
            }
        }
    }

    // 失效检测：真实发一次最小查询，测量耗时
    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        let start = Date()
        let q = "query { Page(page:1, perPage:1) { media(type:ANIME) { id } } }"
        guard let req = makeRequest(query: q, timeout: 10) else {
            completion(false, 0, "地址无效"); return
        }
        URLSession.shared.dataTask(with: req) { data, resp, err in
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            if let err = err { completion(false, ms, "连接失败：\(err.localizedDescription)"); return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            guard (200...299).contains(code) else { completion(false, ms, "HTTP \(code)"); return }
            guard let data = data, (try? JSONDecoder().decode(Resp.self, from: data)) != nil else {
                completion(false, ms, "响应非预期 JSON"); return
            }
            completion(true, ms, "可用 · AniList 真实 API")
        }.resume()
    }

    // MARK: - 真实元数据 -> 标准契约
    private static func convert(_ media: [Media], sourceId: String) -> [Anime] {
        var seen = Set<Int>()
        var out: [Anime] = []
        for m in media {
            guard let mid = m.id, seen.insert(mid).inserted else { continue }
            let t = m.title
            let title = (t?.english?.isEmpty == false ? t?.english : nil)
                ?? (t?.romaji?.isEmpty == false ? t?.romaji : nil)
                ?? t?.native ?? ""
            guard !title.isEmpty else { continue }
            let cover = m.coverImage?.extraLarge ?? m.coverImage?.large ?? ""
            let country = m.countryOfOrigin ?? ""
            let area = country == "JP" ? "日漫" : (country == "CN" ? "国漫" : "海外")
            var cats: [String] = [area]
            for g in (m.genres ?? []) {
                if let c = genreCN[g], !cats.contains(c) { cats.append(c) }
            }
            let year = m.seasonYear.map(String.init) ?? ""
            let score = Double(m.averageScore ?? 0) / 10.0
            let id = "al-live-\(mid)"
            // 分集：真实总集数；长番无总集数时用 API 返回的真实分集标题
            var eps: [AXEpisode] = []
            if let n = m.episodes, n > 0 {
                for i in 1...min(n, 24) {
                    eps.append(AXEpisode(id: "\(id)-ep-\(i)", index: i, title: "第 \(i) 话", sources: []))
                }
            } else {
                let se = m.streamingEpisodes ?? []
                for (i, e) in se.prefix(24).enumerated() {
                    eps.append(AXEpisode(id: "\(id)-ep-\(i + 1)", index: i + 1,
                                         title: e.title ?? "第 \(i + 1) 话", sources: []))
                }
            }
            let updated: String = {
                guard let ts = m.updatedAt else { return "" }
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(secondsFromGMT: 0)
                return f.string(from: Date(timeIntervalSince1970: Double(ts)))
            }()
            out.append(Anime(id: id, title: title,
                             subtitle: t?.native ?? t?.romaji ?? "",
                             coverURL: cover,
                             summary: Self.clean(m.description),
                             categories: cats, area: area, year: year,
                             status: statusCN[m.status ?? ""] ?? "已完结",
                             score: (score * 10).rounded() / 10,
                             updatedAt: updated,
                             tags: (m.genres ?? []) + [m.format ?? "", year, area],
                             hot: m.popularity ?? 0,
                             episodes: eps,
                             sourceId: sourceId))
        }
        return out
    }

    private static func clean(_ s: String?) -> String {
        guard let s = s else { return "" }
        var out = s.replacingOccurrences(of: "<br>", with: "\n")
                   .replacingOccurrences(of: "<br/>", with: "\n")
        if let re = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            out = re.stringByReplacingMatches(in: out, options: [],
                    range: NSRange(out.startIndex..., in: out), withTemplate: "")
        }
        out = out.replacingOccurrences(of: "&quot;", with: "\"")
                 .replacingOccurrences(of: "&#039;", with: "'")
                 .replacingOccurrences(of: "&amp;", with: "&")
        return String(out.prefix(420))
    }
}
