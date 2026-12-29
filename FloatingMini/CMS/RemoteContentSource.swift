import Foundation

// 远程 CMS 内容源：按标准 JSON 契约从用户自有 / 已授权的服务抓取数据。
// 契约：GET {baseURL}/catalog.json  -> CatalogPayload（字段见 Models/CMSModels.swift 与 README）
// 支持可选 apiKey（Authorization: Bearer）。所有解析在模型层容错，缺字段不致命。
final class RemoteContentSource: ContentSource {

    let config: SourceConfig

    init(config: SourceConfig) { self.config = config }

    private var catalogURL: URL? {
        let base = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        if base.lowercased().hasSuffix(".json") { return URL(string: base) }
        var s = base
        if s.hasSuffix("/") { s.removeLast() }
        return URL(string: s + "/catalog.json")
    }

    private func makeRequest(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if !config.apiKey.isEmpty {
            req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    func fetchCatalog(_ completion: @escaping (Result<CatalogPayload, Error>) -> Void) {
        guard let url = catalogURL else { completion(.failure(AXError.invalidURL)); return }
        let req = makeRequest(url, timeout: 20)
        URLSession.shared.dataTask(with: req) { data, resp, err in
            if let err = err { completion(.failure(err)); return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            guard (200...299).contains(code) else { completion(.failure(AXError.badResponse(code))); return }
            guard let data = data, !data.isEmpty else { completion(.failure(AXError.emptyData)); return }
            do {
                let payload = try JSONDecoder().decode(CatalogPayload.self, from: data)
                completion(.success(payload))
            } catch {
                completion(.failure(AXError.decode(error.localizedDescription)))
            }
        }.resume()
    }

    // 失效检测：真实发起一次网络请求，测量耗时并判断返回是否合法 JSON 目录。
    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        guard let url = catalogURL else { completion(false, 0, "未配置地址"); return }
        let start = Date()
        let req = makeRequest(url, timeout: 8)
        URLSession.shared.dataTask(with: req) { data, resp, err in
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            if let err = err { completion(false, ms, "连接失败：\(err.localizedDescription)"); return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            guard (200...299).contains(code) else { completion(false, ms, "HTTP \(code)"); return }
            guard let data = data else { completion(false, ms, "无响应数据"); return }
            if (try? JSONDecoder().decode(CatalogPayload.self, from: data)) != nil {
                completion(true, ms, "可用 · \(data.count) 字节")
            } else {
                completion(false, ms, "返回非标准 JSON 契约")
            }
        }.resume()
    }
}
