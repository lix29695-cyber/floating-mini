import Foundation

// 播放源系统：负责播放地址检测与多来源排序。
// 与 CMS（内容信息）和 Player（解码播放）完全独立：输入 [PlayURL]，输出可达性结果与有序线路。
final class PlaySourceResolver {
    static let shared = PlaySourceResolver()
    private init() {}

    // 单个地址真实可达性检测：先 HEAD，不支持则 GET Range 取前若干字节判断。
    func detect(_ p: PlayURL, _ completion: @escaping (Bool, Int, String) -> Void) {
        guard let url = URL(string: p.url), url.scheme?.hasPrefix("http") == true else {
            completion(false, 0, "地址无效"); return
        }
        let start = Date()
        var head = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        head.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: head) { _, resp, err in
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            if err == nil, (200...299).contains(code) {
                completion(true, ms, "可达 · HTTP \(code)")
                return
            }
            // HEAD 不支持则退回 Range GET
            var get = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            get.httpMethod = "GET"
            get.setValue("bytes=0-1024", forHTTPHeaderField: "Range")
            URLSession.shared.dataTask(with: get) { data, resp2, err2 in
                let ms2 = Int(Date().timeIntervalSince(start) * 1000)
                let c2 = (resp2 as? HTTPURLResponse)?.statusCode ?? -1
                if let e = err2 { completion(false, ms2, "连接失败：\(e.localizedDescription)"); return }
                guard (200...206).contains(c2) else { completion(false, ms2, "HTTP \(c2)"); return }
                if let d = data, !d.isEmpty {
                    let head = String(data: d.prefix(512), encoding: .utf8) ?? ""
                    if p.type == "hls" || p.url.lowercased().contains(".m3u8") {
                        completion(head.contains("#EXTM3U"), ms2,
                                   head.contains("#EXTM3U") ? "HLS 有效" : "返回非 m3u8")
                    } else { completion(true, ms2, "可达 · \(d.count) 字节") }
                } else { completion(false, ms2, "无数据") }
            }.resume()
        }.resume()
    }

    // 批量检测（后台管理用），结果按输入顺序返回
    func detectAll(_ sources: [PlayURL], done: @escaping ([(PlayURL, Bool, Int, String)]) -> Void) {
        var results = [(PlayURL, Bool, Int, String)]()
        let lock = NSLock()
        let group = DispatchGroup()
        for p in sources {
            group.enter()
            detect(p) { ok, ms, note in
                lock.lock(); results.append((p, ok, ms, note)); lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let order = sources.map { $0.id }
            done(results.sorted { a, b in
                (order.firstIndex(of: a.0.id) ?? 0) < (order.firstIndex(of: b.0.id) ?? 0)
            })
        }
    }

    // 线路排序：优先使用上次成功的线路，其余按原始顺序。
    static func ordered(_ sources: [PlayURL], preferredId: String?) -> [PlayURL] {
        guard let pid = preferredId, let hit = sources.first(where: { $0.id == pid }) else { return sources }
        return [hit] + sources.filter { $0.id != pid }
    }
}
