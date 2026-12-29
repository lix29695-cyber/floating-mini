import Foundation

// ============================================================================
// 播放源系统 · 数据契约（独立于 CMS 与 AVPlayer）
//
// 设计要点：播放地址不再写死在 CMS 的本地库里，而是以 (animeId, episodeId)
// 为键独立绑定。这样来自 AniList / Kitsu CDN 契约的「真实动漫 + 真实剧集」
// 也能在运行时关联上「真实播放地址」，三者关联不依赖重新编译 IPA。
// ============================================================================

extension Notification.Name {
    static let axPlaybackChanged = Notification.Name("ax.playback.changed")
}

// MARK: - 明确的结构化播放错误（要求：地址失效时显示明确错误）
enum PlaybackError: LocalizedError, Equatable {
    case notConfigured                      // 该集未关联任何播放地址
    case invalidURL(String)                 // 地址格式无效
    case unsupportedScheme(String)          // 非 http/https
    case unreachable(String)                // 连接失败 / HTTP 异常
    case invalidHLS(String)                 // m3u8 内容不合法
    case unauthorized(String)               // 401/403 / 授权缺失
    case licenseRequired(String)            // 需要 DRM 许可证（正版平台）
    case decodeFailed(String)               // AVPlayer 解码失败
    case providerFailed(String, String)     // 某个播放源失败
    case allFailed(Int, String)             // 全部线路失败

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "该集尚未关联播放地址"
        case .invalidURL(let u):
            return "播放地址格式无效：\(u)"
        case .unsupportedScheme(let s):
            return "不支持的协议「\(s)」，仅支持 http/https 的 m3u8 与 mp4"
        case .unreachable(let m):
            return "播放地址不可达：\(m)"
        case .invalidHLS(let m):
            return "HLS 地址无效：\(m)"
        case .unauthorized(let m):
            return "授权失效或未授权：\(m)"
        case .licenseRequired(let m):
            return "该来源需要 DRM 播放许可证：\(m)"
        case .decodeFailed(let m):
            return "视频解码失败：\(m)"
        case .providerFailed(let n, let m):
            return "播放源「\(n)」失败：\(m)"
        case .allFailed(let n, let m):
            return "全部 \(n) 条线路均不可用：\(m)"
        }
    }

    // 给用户的可操作建议
    var recovery: String {
        switch self {
        case .notConfigured:
            return "请到「我的 → 播放源管理 → 剧集地址绑定」选择该番剧与剧集，添加你有权使用的 m3u8 / mp4 地址；或接入已授权的播放源订阅/平台接口。"
        case .invalidURL, .unsupportedScheme:
            return "检查地址是否完整（含 https://）、不要带多余空格；仅支持 HLS(.m3u8) 与 MP4。"
        case .unreachable, .invalidHLS:
            return "可在播放源管理中点「检测」确认状态；如已失效请改用备用线路或更新地址。"
        case .unauthorized, .licenseRequired:
            return "在「播放源管理 → 平台授权」填写有效的 API Key / OAuth 令牌 / 签名接口；正版平台需先取得商业授权。"
        case .decodeFailed, .allFailed:
            return "尝试切换备用线路，或改用标准 HLS / MP4 编码（H.264 + AAC）。"
        case .providerFailed:
            return "检查该播放源配置与网络，或在播放源管理中停用该源。"
        }
    }

    var title: String {
        switch self {
        case .notConfigured: return "未配置播放地址"
        case .unauthorized, .licenseRequired: return "授权问题"
        case .decodeFailed, .allFailed: return "播放失败"
        default: return "播放地址失效"
        }
    }
}

// MARK: - 正版视频平台授权接口预留（要求 8）
// 真实覆盖主流授权方式：无 / API Key / Bearer Token / OAuth2 客户端凭据 / 签名播放 URL。
// 代码路径是真实可用的（会真的发 token 请求、附加请求头），但不伪造任何视频流；
// 未配置授权时返回 .unauthorized 明确错误。
struct PlatformAuthorization: Codable, Equatable {
    var scheme: String                    // "none" | "apiKey" | "bearer" | "oauth2" | "signedURL"
    var clientId: String
    var clientSecret: String
    var accessToken: String
    var refreshToken: String
    var tokenEndpoint: String             // oauth2 / signedURL 的换取地址
    var scope: String
    var expiresAt: String
    var extraHeaders: [String: String]    // 自定义请求头（如 X-Api-Key）

    init(scheme: String = "none", clientId: String = "", clientSecret: String = "",
         accessToken: String = "", refreshToken: String = "", tokenEndpoint: String = "",
         scope: String = "", expiresAt: String = "", extraHeaders: [String: String] = [:]) {
        self.scheme = scheme; self.clientId = clientId; self.clientSecret = clientSecret
        self.accessToken = accessToken; self.refreshToken = refreshToken
        self.tokenEndpoint = tokenEndpoint; self.scope = scope
        self.expiresAt = expiresAt; self.extraHeaders = extraHeaders
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        scheme = (try? c.decode(String.self, forKey: .scheme)) ?? "none"
        clientId = (try? c.decode(String.self, forKey: .clientId)) ?? ""
        clientSecret = (try? c.decode(String.self, forKey: .clientSecret)) ?? ""
        accessToken = (try? c.decode(String.self, forKey: .accessToken)) ?? ""
        refreshToken = (try? c.decode(String.self, forKey: .refreshToken)) ?? ""
        tokenEndpoint = (try? c.decode(String.self, forKey: .tokenEndpoint)) ?? ""
        scope = (try? c.decode(String.self, forKey: .scope)) ?? ""
        expiresAt = (try? c.decode(String.self, forKey: .expiresAt)) ?? ""
        extraHeaders = (try? c.decode([String: String].self, forKey: .extraHeaders)) ?? [:]
    }
    var isConfigured: Bool {
        switch scheme {
        case "apiKey": return !clientSecret.isEmpty || !extraHeaders.isEmpty
        case "bearer": return !accessToken.isEmpty
        case "oauth2": return !tokenEndpoint.isEmpty && !clientId.isEmpty && !clientSecret.isEmpty
        case "signedURL": return !tokenEndpoint.isEmpty
        default: return false
        }
    }
    var display: String {
        switch scheme {
        case "apiKey": return "API Key"
        case "bearer": return "Bearer Token"
        case "oauth2": return "OAuth 2.0"
        case "signedURL": return "签名播放 URL"
        default: return "无（公开/本地地址）"
        }
    }
}

// MARK: - 播放源配置（可插拔，运行时增删改，不重编译）
struct PlaySourceProviderConfig: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var kind: String            // "custom" | "subscription" | "platform"
    var baseURL: String         // subscription: playback.json 完整地址；platform: 播放解析接口
    var enabled: Bool
    var priority: Int
    var authorization: PlatformAuthorization
    var lastStatus: String
    var lastChecked: String
    var latencyMs: Int
    var note: String

    init(id: String = UUID().uuidString, name: String = "", kind: String = "custom",
         baseURL: String = "", enabled: Bool = true, priority: Int = 0,
         authorization: PlatformAuthorization = PlatformAuthorization(),
         lastStatus: String = "未知", lastChecked: String = "", latencyMs: Int = 0, note: String = "") {
        self.id = id; self.name = name; self.kind = kind; self.baseURL = baseURL
        self.enabled = enabled; self.priority = priority; self.authorization = authorization
        self.lastStatus = lastStatus; self.lastChecked = lastChecked
        self.latencyMs = latencyMs; self.note = note
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "播放源"
        kind = (try? c.decode(String.self, forKey: .kind)) ?? "custom"
        baseURL = (try? c.decode(String.self, forKey: .baseURL)) ?? ""
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        priority = (try? c.decode(Int.self, forKey: .priority)) ?? 0
        authorization = (try? c.decode(PlatformAuthorization.self, forKey: .authorization)) ?? PlatformAuthorization()
        lastStatus = (try? c.decode(String.self, forKey: .lastStatus)) ?? "未知"
        lastChecked = (try? c.decode(String.self, forKey: .lastChecked)) ?? ""
        latencyMs = (try? c.decode(Int.self, forKey: .latencyMs)) ?? 0
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
    }
    var kindDisplay: String {
        switch kind {
        case "subscription": return "授权订阅 JSON"
        case "platform": return "正版平台授权接口"
        default: return "用户自定义地址"
        }
    }
}

// MARK: - 绑定：一部动漫的某一集 → 多条备用播放地址（要求 5、6）
struct PlaybackBinding: Codable, Equatable, Identifiable {
    var id: String                 // "animeId::episodeId"
    var animeId: String
    var episodeId: String
    var animeTitle: String         // 冗余展示用，不参与逻辑
    var episodeTitle: String
    var sources: [PlayURL]         // 多个备用地址，失败自动切换
    var providerId: String
    var updatedAt: String

    static func key(animeId: String, episodeId: String) -> String { animeId + "::" + episodeId }

    init(animeId: String = "", episodeId: String = "", animeTitle: String = "",
         episodeTitle: String = "", sources: [PlayURL] = [], providerId: String = "custom",
         updatedAt: String = "") {
        self.id = PlaybackBinding.key(animeId: animeId, episodeId: episodeId)
        self.animeId = animeId; self.episodeId = episodeId
        self.animeTitle = animeTitle; self.episodeTitle = episodeTitle
        self.sources = sources; self.providerId = providerId; self.updatedAt = updatedAt
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        animeId = (try? c.decode(String.self, forKey: .animeId)) ?? ""
        episodeId = (try? c.decode(String.self, forKey: .episodeId)) ?? ""
        id = (try? c.decode(String.self, forKey: .id)) ?? PlaybackBinding.key(animeId: animeId, episodeId: episodeId)
        animeTitle = (try? c.decode(String.self, forKey: .animeTitle)) ?? ""
        episodeTitle = (try? c.decode(String.self, forKey: .episodeTitle)) ?? ""
        sources = (try? c.decode([PlayURL].self, forKey: .sources)) ?? []
        providerId = (try? c.decode(String.self, forKey: .providerId)) ?? "custom"
        updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
    }
}

// MARK: - 独立持久化容器
struct PlaybackStore: Codable, Equatable {
    var providers: [PlaySourceProviderConfig]
    var bindings: [PlaybackBinding]
    init(providers: [PlaySourceProviderConfig] = [], bindings: [PlaybackBinding] = []) {
        self.providers = providers; self.bindings = bindings
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        providers = (try? c.decode([PlaySourceProviderConfig].self, forKey: .providers)) ?? []
        bindings = (try? c.decode([PlaybackBinding].self, forKey: .bindings)) ?? []
    }
}

// MARK: - 授权订阅源标准契约 playback.json
// 由「你有权使用的」服务端生成，App 只读取 (animeId, episodeId) -> [PlayURL] 映射。
struct PlaybackFeedItem: Codable, Equatable {
    var animeId: String
    var episodeId: String
    var sources: [PlayURL]
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        animeId = (try? c.decode(String.self, forKey: .animeId)) ?? ""
        episodeId = (try? c.decode(String.self, forKey: .episodeId)) ?? ""
        sources = (try? c.decode([PlayURL].self, forKey: .sources)) ?? []
    }
    init(animeId: String = "", episodeId: String = "", sources: [PlayURL] = []) {
        self.animeId = animeId; self.episodeId = episodeId; self.sources = sources
    }
}
struct PlaybackFeed: Codable, Equatable {
    var version: String
    var updatedAt: String
    var providerId: String
    var note: String
    var items: [PlaybackFeedItem]
    init(version: String = "1.0", updatedAt: String = "", providerId: String = "",
         note: String = "", items: [PlaybackFeedItem] = []) {
        self.version = version; self.updatedAt = updatedAt
        self.providerId = providerId; self.note = note; self.items = items
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(String.self, forKey: .version)) ?? "1.0"
        updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
        providerId = (try? c.decode(String.self, forKey: .providerId)) ?? ""
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        items = (try? c.decode([PlaybackFeedItem].self, forKey: .items)) ?? []
    }
}
