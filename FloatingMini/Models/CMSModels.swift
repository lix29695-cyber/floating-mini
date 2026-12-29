import Foundation

// ============================================================================
// 标准 CMS 数据契约（同时也是远程内容源 / 批量导入 JSON 的格式）
// 所有字段均容错解码，远程源缺字段不会导致整源解析失败。
// ============================================================================

struct AXCategory: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    init(id: String = UUID().uuidString, name: String = "") {
        self.id = id; self.name = name
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
    }
}

struct PlayURL: Codable, Equatable, Identifiable {
    var id: String
    var name: String      // 播放来源名称，如 "线路一 / 官方源"
    var url: String       // m3u8 或 mp4
    var type: String      // "hls" | "mp4"
    var quality: String   // "高清" / "蓝光" 等
    init(id: String = UUID().uuidString, name: String = "", url: String = "",
         type: String = "hls", quality: String = "高清") {
        self.id = id; self.name = name; self.url = url; self.type = type; self.quality = quality
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "播放源"
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        type = (try? c.decode(String.self, forKey: .type)) ?? "hls"
        quality = (try? c.decode(String.self, forKey: .quality)) ?? "高清"
    }
}

struct AXEpisode: Codable, Equatable, Identifiable {
    var id: String
    var index: Int
    var title: String
    var sources: [PlayURL]     // 多个播放来源，失败自动切换
    init(id: String = UUID().uuidString, index: Int = 1, title: String = "", sources: [PlayURL] = []) {
        self.id = id; self.index = index; self.title = title; self.sources = sources
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        index = (try? c.decode(Int.self, forKey: .index)) ?? 1
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        sources = (try? c.decode([PlayURL].self, forKey: .sources)) ?? []
    }
}

struct Anime: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var subtitle: String
    var coverURL: String          // 远程源可提供真实网络封面
    var summary: String
    var categories: [String]      // 分类名，如 ["热血","冒险"]
    var area: String              // 日漫 / 国漫 / 欧美 ...
    var year: String
    var status: String            // 连载中 / 已完结
    var score: Double
    var updatedAt: String         // 更新时间（字符串，ISO 或 yyyy-MM-dd）
    var tags: [String]
    var hot: Int                  // 热度（用于热门推荐 / 排行榜）
    var episodes: [AXEpisode]
    var sourceId: String          // 归属内容源

    init(id: String = UUID().uuidString, title: String = "", subtitle: String = "",
         coverURL: String = "", summary: String = "", categories: [String] = [],
         area: String = "", year: String = "", status: String = "已完结",
         score: Double = 8.0, updatedAt: String = "", tags: [String] = [],
         hot: Int = 0, episodes: [AXEpisode] = [], sourceId: String = "") {
        self.id = id; self.title = title; self.subtitle = subtitle; self.coverURL = coverURL
        self.summary = summary; self.categories = categories; self.area = area
        self.year = year; self.status = status; self.score = score
        self.updatedAt = updatedAt; self.tags = tags; self.hot = hot
        self.episodes = episodes; self.sourceId = sourceId
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? "未命名"
        subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        coverURL = (try? c.decode(String.self, forKey: .coverURL)) ?? ""
        summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        categories = (try? c.decode([String].self, forKey: .categories)) ?? []
        area = (try? c.decode(String.self, forKey: .area)) ?? ""
        year = (try? c.decode(String.self, forKey: .year)) ?? ""
        status = (try? c.decode(String.self, forKey: .status)) ?? "已完结"
        score = (try? c.decode(Double.self, forKey: .score)) ?? 8.0
        updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        hot = (try? c.decode(Int.self, forKey: .hot)) ?? 0
        episodes = (try? c.decode([AXEpisode].self, forKey: .episodes)) ?? []
        sourceId = (try? c.decode(String.self, forKey: .sourceId)) ?? ""
    }
}

struct CatalogPayload: Codable, Equatable {
    var version: String
    var updatedAt: String
    var categories: [AXCategory]
    var animes: [Anime]
    init(version: String = "1.0", updatedAt: String = "", categories: [AXCategory] = [], animes: [Anime] = []) {
        self.version = version; self.updatedAt = updatedAt
        self.categories = categories; self.animes = animes
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(String.self, forKey: .version)) ?? "1.0"
        updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
        categories = (try? c.decode([AXCategory].self, forKey: .categories)) ?? []
        animes = (try? c.decode([Anime].self, forKey: .animes)) ?? []
    }
}

// 内容源配置：运行时可增删改，不依赖重新编译 IPA。
struct SourceConfig: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var kind: String        // "builtin" | "remote" | "local"
    var baseURL: String     // remote: CMS 根地址（拼 /catalog.json）
    var apiKey: String
    var enabled: Bool
    var priority: Int
    var lastStatus: String  // "未知" / "可用" / "失效" / "检测中"
    var lastChecked: String
    var latencyMs: Int
    init(id: String = UUID().uuidString, name: String = "", kind: String = "remote",
         baseURL: String = "", apiKey: String = "", enabled: Bool = true,
         priority: Int = 0, lastStatus: String = "未知", lastChecked: String = "", latencyMs: Int = 0) {
        self.id = id; self.name = name; self.kind = kind; self.baseURL = baseURL
        self.apiKey = apiKey; self.enabled = enabled; self.priority = priority
        self.lastStatus = lastStatus; self.lastChecked = lastChecked; self.latencyMs = latencyMs
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "内容源"
        kind = (try? c.decode(String.self, forKey: .kind)) ?? "remote"
        baseURL = (try? c.decode(String.self, forKey: .baseURL)) ?? ""
        apiKey = (try? c.decode(String.self, forKey: .apiKey)) ?? ""
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        priority = (try? c.decode(Int.self, forKey: .priority)) ?? 0
        lastStatus = (try? c.decode(String.self, forKey: .lastStatus)) ?? "未知"
        lastChecked = (try? c.decode(String.self, forKey: .lastChecked)) ?? ""
        latencyMs = (try? c.decode(Int.self, forKey: .latencyMs)) ?? 0
    }
}

// 本地录入/导入库（后台管理的对象），持久化到 UserDefaults。
struct LocalLibrary: Codable, Equatable {
    var categories: [AXCategory]
    var animes: [Anime]
    init(categories: [AXCategory] = [], animes: [Anime] = []) {
        self.categories = categories; self.animes = animes
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        categories = (try? c.decode([AXCategory].self, forKey: .categories)) ?? []
        animes = (try? c.decode([Anime].self, forKey: .animes)) ?? []
    }
}

struct RemoteEntry: Codable, Equatable {
    var sourceId: String
    var payload: CatalogPayload
}
struct RemoteCache: Codable, Equatable {
    var entries: [RemoteEntry]
    init(entries: [RemoteEntry] = []) { self.entries = entries }
}
