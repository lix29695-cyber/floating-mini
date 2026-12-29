import Foundation

// ============================================================================
// 播放源系统 · 可插拔 Provider 协议
// 与 CMS 内容源（ContentSource）和 AVPlayer（PlayerEngine）互不依赖。
// 任何实现都能被 PlaySourceManager 装载，用于把「剧集」解析成「可播放地址」。
// ============================================================================

protocol PlaySourceProviding: AnyObject {
    var config: PlaySourceProviderConfig { get }
    /// 加载该源提供的全部 (animeId, episodeId) -> [PlayURL] 映射
    func load(_ completion: @escaping (Result<[PlaybackFeedItem], PlaybackError>) -> Void)
    /// 真实网络/连通性检测
    func check(_ completion: @escaping (_ ok: Bool, _ latencyMs: Int, _ note: String) -> Void)
}

// MARK: - 通用授权请求构造（正版平台授权接口预留的真实代码路径）
enum AXAuthorizedRequest {
    /// 依据授权方案为请求附加凭据；OAuth2 会真实发起一次令牌交换。
    static func apply(_ auth: PlatformAuthorization, to url: URL,
                      completion: @escaping (Result<URLRequest, PlaybackError>) -> Void) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.setValue("AXAnime/3.0", forHTTPHeaderField: "User-Agent")
        for (k, v) in auth.extraHeaders { req.setValue(v, forHTTPHeaderField: k) }

        switch auth.scheme {
        case "bearer":
            guard !auth.accessToken.isEmpty else {
                completion(.failure(.unauthorized("缺少 Bearer access_token"))); return
            }
            req.setValue("Bearer " + auth.accessToken, forHTTPHeaderField: "Authorization")
            completion(.success(req))

        case "apiKey":
            guard !auth.clientSecret.isEmpty else {
                completion(.failure(.unauthorized("缺少 API Key"))); return
            }
            let headerName = auth.clientId.isEmpty ? "X-Api-Key" : auth.clientId
            req.setValue(auth.clientSecret, forHTTPHeaderField: headerName)
            req.setValue("Bearer " + auth.clientSecret, forHTTPHeaderField: "Authorization")
            completion(.success(req))

        case "oauth2":
            guard let ep = URL(string: auth.tokenEndpoint), !auth.clientId.isEmpty, !auth.clientSecret.isEmpty else {
                completion(.failure(.unauthorized("OAuth2 需配置 tokenEndpoint / clientId / clientSecret"))); return
            }
            var token = URLRequest(url: ep, timeoutInterval: 12)
            token.httpMethod = "POST"
            token.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var parts = ["grant_type=client_credentials",
                         "client_id=" + ax_percent(auth.clientId),
                         "client_secret=" + ax_percent(auth.clientSecret)]
            if !auth.scope.isEmpty { parts.append("scope=" + ax_percent(auth.scope)) }
            token.httpBody = parts.joined(separator: "&").data(using: .utf8)
            URLSession.shared.dataTask(with: token) { data, resp, err in
                if let e = err { completion(.failure(.unauthorized("令牌请求失败：\(e.localizedDescription)"))); return }
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                guard (200...299).contains(code), let d = data else {
                    completion(.failure(.unauthorized("授权服务器返回 \(code)"))); return
                }
                guard let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let at = obj["access_token"] as? String, !at.isEmpty else {
                    completion(.failure(.unauthorized("令牌响应缺少 access_token"))); return
                }
                req.setValue("Bearer " + at, forHTTPHeaderField: "Authorization")
                completion(.success(req))
            }.resume()

        default:
            completion(.success(req))   // none / signedURL：先按公开请求尝试
        }
    }
}

func ax_percent(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
}

// MARK: - ① 用户自定义地址源（本地绑定，不联网）
final class CustomBindingProvider: PlaySourceProviding {
    let config: PlaySourceProviderConfig
    private let bindings: () -> [PlaybackBinding]

    init(config: PlaySourceProviderConfig, bindings: @escaping () -> [PlaybackBinding]) {
        self.config = config; self.bindings = bindings
    }
    func load(_ completion: @escaping (Result<[PlaybackFeedItem], PlaybackError>) -> Void) {
        let items = bindings().map {
            PlaybackFeedItem(animeId: $0.animeId, episodeId: $0.episodeId, sources: $0.sources)
        }
        completion(.success(items))
    }
    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        let n = bindings().reduce(0) { $0 + $1.sources.count }
        completion(true, 0, "本地绑定 · \(bindings().count) 集 / \(n) 条线路")
    }
}

// MARK: - ② 授权订阅 JSON 源（标准 playback.json 契约）
// 只请求「你有权使用的」服务端；支持 API Key / Bearer / OAuth2 授权头。
final class SubscriptionProvider: PlaySourceProviding {
    let config: PlaySourceProviderConfig
    private var cached: [PlaybackFeedItem] = []

    init(config: PlaySourceProviderConfig) { self.config = config }

    func load(_ completion: @escaping (Result<[PlaybackFeedItem], PlaybackError>) -> Void) {
        guard !config.baseURL.isEmpty, let url = URL(string: config.baseURL) else {
            completion(.failure(.providerFailed(config.name, "未配置订阅地址"))); return
        }
        AXAuthorizedRequest.apply(config.authorization, to: url) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e): completion(.failure(e)); return
            case .success(var req):
                req.setValue("application/json", forHTTPHeaderField: "Accept")
                URLSession.shared.dataTask(with: req) { data, resp, err in
                    if let e = err {
                        completion(.failure(.providerFailed(self.config.name, "连接失败：\(e.localizedDescription)"))); return
                    }
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                    if code == 401 || code == 403 {
                        completion(.failure(.unauthorized("\(self.config.name) 返回 HTTP \(code)，请检查授权凭据"))); return
                    }
                    guard (200...299).contains(code), let d = data else {
                        completion(.failure(.providerFailed(self.config.name, "HTTP \(code)"))); return
                    }
                    do {
                        let feed = try JSONDecoder().decode(PlaybackFeed.self, from: d)
                        self.cached = feed.items
                        completion(.success(feed.items))
                    } catch {
                        completion(.failure(.providerFailed(self.config.name, "JSON 解析失败：\(error.localizedDescription)")))
                    }
                }.resume()
            }
        }
    }

    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        let start = Date()
        load { [weak self] r in
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            switch r {
            case .success(let items):
                let n = items.reduce(0) { $0 + $1.sources.count }
                completion(true, ms, "契约有效 · \(items.count) 集 / \(n) 条线路")
            case .failure(let e):
                completion(false, ms, e.errorDescription ?? "失效")
            }
        }
    }
}

// MARK: - ③ 正版视频平台授权接口适配器（预留，需商业授权）
// 覆盖 Partner API 的典型形态：授权 → 请求剧集播放地址接口 → 返回签名 m3u8/mp4。
// 若平台返回 DRM 许可证要求或授权未配置，给出明确错误，绝不伪造/绕过。
final class AuthoredPlatformProvider: PlaySourceProviding {
    let config: PlaySourceProviderConfig

    init(config: PlaySourceProviderConfig) { self.config = config }

    func load(_ completion: @escaping (Result<[PlaybackFeedItem], PlaybackError>) -> Void) {
        if config.baseURL.isEmpty {
            completion(.failure(.licenseRequired("「\(config.name)」尚未配置授权播放接口地址。需与该平台签订商业/合作授权后，把 Partner API 的剧集播放地址端点填到此处。")))
            return
        }
        guard let url = URL(string: config.baseURL) else {
            completion(.failure(.invalidURL(config.baseURL))); return
        }
        AXAuthorizedRequest.apply(config.authorization, to: url) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let e): completion(.failure(e)); return
            case .success(var req):
                req.setValue("application/json", forHTTPHeaderField: "Accept")
                URLSession.shared.dataTask(with: req) { data, resp, err in
                    if let e = err { completion(.failure(.providerFailed(self.config.name, e.localizedDescription))); return }
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                    if code == 401 || code == 403 {
                        completion(.failure(.unauthorized("\(self.config.name) 授权无效（HTTP \(code)），请更新 API Key / OAuth 令牌"))); return
                    }
                    guard (200...299).contains(code), let d = data else {
                        completion(.failure(.providerFailed(self.config.name, "HTTP \(code)"))); return
                    }
                    // 平台若返回标准 playback.json 契约，直接解析；否则提示需要对应平台的适配/DRM 授权。
                    if let feed = try? JSONDecoder().decode(PlaybackFeed.self, from: d), !feed.items.isEmpty {
                        completion(.success(feed.items)); return
                    }
                    if let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                       obj["drm"] != nil || obj["licenseUrl"] != nil || obj["license_url"] != nil {
                        completion(.failure(.licenseRequired("\(self.config.name) 返回 DRM 保护内容，AVPlayer 需集成 FairPlay / Widevine 许可证才能播放。")))
                        return
                    }
                    completion(.failure(.licenseRequired("\(self.config.name) 返回的数据不是标准 playback.json 契约；请在取得授权后按平台文档补充字段映射适配器。")))
                }.resume()
            }
        }
    }

    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        let start = Date()
        load { [weak self] r in
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            switch r {
            case .success(let items): completion(true, ms, "授权有效 · \(items.count) 集")
            case .failure(let e): completion(false, ms, e.errorDescription ?? "未就绪")
            }
        }
    }
}
