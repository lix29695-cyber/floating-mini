import UIKit

// ============================================================================
// 播放源管理界面（独立模块 UI）
// 我的 → 播放源管理；与「内容源管理」并列，职责完全分离：
//   CMS 内容源   → 管动漫资料（AniList/Kitsu 等元数据）
//   播放源管理   → 管 m3u8/MP4 地址、授权接口、剧集绑定
// ============================================================================

final class PlaySourceManageViewController: AdminListViewController {

    init() { super.init(title: "播放源管理", items: []) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        reloadItems = { _ in Self.rootItems() }
        super.viewDidLoad()
    }

    private static func rootItems() -> [AdminItem] {
        let m = PlaySourceManager.shared
        let bound = m.bindings().count
        let lines = m.allSources().count
        let withURL = m.allSources().filter { !$0.url.isEmpty }.count
        return [
            AdminItem(title: "🎞 播放源列表", subtitle: "\(m.providers().count) 个源 · 自定义 / 授权订阅 / 正版平台接口") { vc in
                vc.push(providerManage())
            },
            AdminItem(title: "🔗 剧集地址绑定", subtitle: "\(bound) 集已绑定 · \(lines) 条线路（\(withURL) 条已填地址）") { vc in
                vc.push(animePicker())
            },
            AdminItem(title: "⬇️ 导入 playback.json", subtitle: "批量导入「剧集 → 多备用地址」标准契约") { vc in
                let t = TextViewController(title: "粘贴 playback.json", text: "", editable: true)
                t.onSave = { text in
                    switch m.importFeedJSON(text) {
                    case .success(let n): vc.ax_alert("导入成功", "新增 \(n) 条线路绑定")
                    case .failure(let e): vc.ax_alert("导入失败", e.localizedDescription)
                    }
                }
                vc.push(t)
            },
            AdminItem(title: "📤 导出绑定 JSON", subtitle: "导出全部绑定，可备份或交给自有服务端") { vc in
                vc.push(TextViewController(title: "导出 playback.json", text: m.exportFeedJSON(), editable: false))
            },
            AdminItem(title: "🩺 检测全部播放源", subtitle: "真实网络探测每个源与授权状态") { vc in
                var report: [String] = []
                m.checkAllProviders(progress: { _, _, s in report.append(s) }) {
                    vc.ax_alert("检测完成", report.joined(separator: "\n"))
                }
            },
            AdminItem(title: "🩺 检测全部播放地址", subtitle: "逐条探测可达性与 HLS 有效性") { vc in
                vc.ax_alert("地址检测", "正在检测 \(m.allSources().count) 条线路…")
                m.checkAllSources { r in
                    let ok = r.filter { $0.1 }.count
                    let bad = r.filter { !$0.1 }.prefix(12)
                        .map { "❌ \($0.0.name)：\($0.3)" }.joined(separator: "\n")
                    vc.ax_alert("检测完成", "可用 \(ok)/\(r.count)\n" + (bad.isEmpty ? "" : "\n失效明细：\n" + bad))
                }
            },
            AdminItem(title: "🧪 播放器链路自检", subtitle: "用官方公开测试流验证 AVPlayer 解码（明确非动漫内容）") { vc in
                let samples = PlaySourceManager.selfCheckSamples()
                vc.ax_alert("链路自检", "正在检测 \(samples.count) 条官方公开测试流…\n注意：这些不是动漫正片，仅用于确认播放器可用，不会出现在任何番剧列表。")
                PlaySourceResolver.shared.detectAll(samples) { r in
                    let txt = r.map { "\($0.1 ? "✅" : "❌") \($0.0.name) · \($0.3)" }.joined(separator: "\n")
                    vc.ax_alert("自检结果", txt)
                }
            },
            AdminItem(title: "ℹ️ 正版平台授权接口说明", subtitle: "调研结论 / 授权方式 / 接入步骤") { vc in
                vc.ax_alert("正版平台授权接口", Self.platformNote)
            },
            AdminItem(title: "📄 导出播放源配置", subtitle: "Provider 配置与授权方案（不含敏感令牌明文备份建议）") { vc in
                vc.push(TextViewController(title: "播放源配置", text: m.exportProvidersJSON(), editable: false))
            }
        ]
    }

    static let platformNote = """
    调研结论（真实公开信息）：

    • 哔哩哔哩开放平台：有官方 OAuth 2.0、视频管理、数据开放、iOS SDK 与 Webhooks，但属于「账号/创作/数据」开放能力，不向第三方直接开放番剧正片 m3u8。
    • Aniflixx 等 Partner API：提供 apiKey/apiSecret + authenticate + getContentCatalog + getEpisodeStream（返回 stream_url），是最接近「授权播放接口」的形态，需签约成为合作方。
    • Crunchyroll / Netflix / HIDIVE / 爱奇艺·腾讯动漫：无公开可直接取流的开发者 API，正片受 DRM（FairPlay / Widevine / PlayReady）与签名令牌保护，需商业授权。
    • AniList / Kitsu / TMDb：只提供元数据与观看渠道归属，不提供视频文件。
    • RetroCrush 等 AVOD/FAST：免费广告支持，但同样无公开播放 API。

    本 App 已在「播放源列表 → 正版平台授权接口」预留：
    API Key / Bearer / OAuth 2.0（客户端凭据，真实发令牌请求）/ 签名播放 URL 四种授权方式，以及标准 playback.json 契约映射。取得商业授权后填入接口地址与凭据即可接入；若平台返回 DRM 许可证要求，会明确提示需集成 FairPlay/Widevine，不会绕过。
    """

    // MARK: - 播放源 Provider 管理
    private static func providerManage() -> AdminListViewController {
        let v = AdminListViewController(title: "播放源列表", items: [])
        v.reloadItems = { _ in
            PlaySourceManager.shared.providers().map { c in
                let status = c.enabled ? c.lastStatus : "已停用"
                return AdminItem(title: (c.enabled ? "🟢 " : "⚪ ") + c.name,
                                 subtitle: "\(c.kindDisplay) · 授权 \(c.authorization.display) · \(status)") { vc in
                    let s = UIAlertController(title: c.name, message: c.note, preferredStyle: .actionSheet)
                    s.addAction(UIAlertAction(title: "编辑 / 配置授权", style: .default) { _ in
                        providerForm(vc, c) { v.refresh() }
                    })
                    s.addAction(UIAlertAction(title: c.enabled ? "停用该源" : "启用该源", style: .default) { _ in
                        PlaySourceManager.shared.toggleProvider(id: c.id); v.refresh()
                    })
                    s.addAction(UIAlertAction(title: "检测该源", style: .default) { _ in
                        let p: PlaySourceProviding
                        switch c.kind {
                        case "subscription": p = SubscriptionProvider(config: c)
                        case "platform": p = AuthoredPlatformProvider(config: c)
                        default: p = CustomBindingProvider(config: c, bindings: { PlaySourceManager.shared.bindings() })
                        }
                        p.check { ok, ms, note in
                            PlaySourceManager.shared.setProviderStatus(id: c.id,
                                status: ok ? "可用" : "失效", note: note, latency: ms)
                            vc.ax_alert(ok ? "源可用" : "源失效", "\(ms)ms\n\(note)\(ok ? "" : "\n\n建议：" + PlaybackError.unreachable(note).recovery)")
                            v.refresh()
                        }
                    })
                    if c.id != "custom" {
                        s.addAction(UIAlertAction(title: "删除该源", style: .destructive) { _ in
                            PlaySourceManager.shared.deleteProvider(id: c.id); v.refresh()
                        })
                    }
                    s.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let pp = s.popoverPresentationController { pp.sourceView = vc.view }
                    vc.present(s, animated: true)
                }
            }
        }
        v.onAdd = { vc in
            let s = UIAlertController(title: "新增播放源", message: "只接入你有权使用的合法来源", preferredStyle: .actionSheet)
            s.addAction(UIAlertAction(title: "用户自定义地址源", style: .default) { _ in
                providerForm(vc, nil, kind: "custom") { v.refresh() }
            })
            s.addAction(UIAlertAction(title: "授权订阅 JSON 源（playback.json）", style: .default) { _ in
                providerForm(vc, nil, kind: "subscription") { v.refresh() }
            })
            s.addAction(UIAlertAction(title: "正版平台授权接口（预留）", style: .default) { _ in
                providerForm(vc, nil, kind: "platform") { v.refresh() }
            })
            s.addAction(UIAlertAction(title: "取消", style: .cancel))
            if let pp = s.popoverPresentationController { pp.sourceView = vc.view }
            vc.present(s, animated: true)
        }
        return v
    }

    private static func providerForm(_ vc: UIViewController, _ existing: PlaySourceProviderConfig?,
                                     kind: String = "subscription", _ done: @escaping () -> Void) {
        let k = existing?.kind ?? kind
        let title = existing == nil ? "新增播放源（\(k == "custom" ? "自定义" : k == "platform" ? "正版平台" : "授权订阅")）" : "编辑播放源"
        let a = UIAlertController(title: title,
                                  message: "授权方式在下方以「授权方案」填写：none / apiKey / bearer / oauth2 / signedURL",
                                  preferredStyle: .alert)
        let fields = ["名称", "接口或订阅地址（baseURL）", "授权方案", "clientId / 头名", "clientSecret / API Key",
                      "accessToken", "tokenEndpoint", "scope", "优先级"]
        for f in fields { a.addTextField { $0.placeholder = f } }
        if let e = existing, let fs = a.textFields {
            let vals = [e.name, e.baseURL, e.authorization.scheme, e.authorization.clientId,
                        e.authorization.clientSecret, e.authorization.accessToken,
                        e.authorization.tokenEndpoint, e.authorization.scope, String(e.priority)]
            for i in 0..<min(fs.count, vals.count) { fs[i].text = vals[i] }
        }
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let fs = a.textFields ?? []
            func val(_ i: Int) -> String { fs.indices.contains(i) ? (fs[i].text ?? "").trimmingCharacters(in: .whitespaces) : "" }
            var c = existing ?? PlaySourceProviderConfig(name: val(0).isEmpty ? "新播放源" : val(0), kind: k)
            c.name = val(0).isEmpty ? c.name : val(0)
            c.baseURL = val(1)
            let auth = PlatformAuthorization(scheme: val(2).isEmpty ? "none" : val(2),
                                             clientId: val(3), clientSecret: val(4),
                                             accessToken: val(5), tokenEndpoint: val(6), scope: val(7))
            c.authorization = auth
            c.priority = Int(val(8)) ?? c.priority
            if existing == nil {
                c.note = k == "platform" ? "正版平台合作授权接口（需商业授权）"
                    : k == "subscription" ? "授权订阅 playback.json 契约" : "用户自定义地址源"
            }
            PlaySourceManager.shared.upsertProvider(c)
            done()
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        vc.present(a, animated: true)
    }

    // MARK: - 剧集地址绑定（真实资料 → 真实剧集 → 真实地址）
    private static func animePicker() -> AdminListViewController {
        let v = AdminListViewController(title: "选择番剧 · 绑定播放地址", items: [])
        v.reloadItems = { _ in
            CMSProvider.shared.allAnimes().map { a in
                let bound = a.episodes.filter { PlaySourceManager.shared.binding(animeId: a.id, episodeId: $0.id) != nil }.count
                return AdminItem(title: a.title, subtitle: "\(a.episodes.count) 集 · 已绑定 \(bound) 集") { vc in
                    vc.push(episodePicker(a))
                }
            }
        }
        return v
    }

    private static func episodePicker(_ anime: Anime) -> AdminListViewController {
        let v = AdminListViewController(title: anime.title + " · 选择剧集", items: [])
        v.reloadItems = { _ in
            anime.episodes.map { e in
                let n = PlaySourceManager.shared.binding(animeId: anime.id, episodeId: e.id)?.sources.count ?? e.sources.count
                let valid = PlaySourceManager.shared.binding(animeId: anime.id, episodeId: e.id)?
                    .sources.filter { !$0.url.isEmpty }.count ?? 0
                return AdminItem(title: "第 \(e.index) 集 · \(e.title)",
                                 subtitle: "\(n) 条线路 · \(valid) 条已填地址") { vc in
                    vc.push(lineManage(anime, e))
                }
            }
        }
        return v
    }

    private static func lineManage(_ anime: Anime, _ ep: AXEpisode) -> AdminListViewController {
        let v = AdminListViewController(title: "第 \(ep.index) 集 · 播放线路", items: [])
        func lines() -> [PlayURL] {
            if let b = PlaySourceManager.shared.binding(animeId: anime.id, episodeId: ep.id) { return b.sources }
            return ep.sources   // 兼容契约内自带的地址（只读展示）
        }
        v.reloadItems = { _ in
            lines().map { p in
                let ok = !p.url.isEmpty
                return AdminItem(title: (ok ? "🔗 " : "⚠️ ") + p.name + " · " + p.quality,
                                 subtitle: ok ? p.url : "（未填地址）播放时会报「未配置播放地址」") { vc in
                    let s = UIAlertController(title: p.name, message: p.url.isEmpty ? "该线路尚未填写地址" : p.url,
                                              preferredStyle: .actionSheet)
                    s.addAction(UIAlertAction(title: "编辑 / 填写地址", style: .default) { _ in
                        lineForm(vc, p) { q in
                            PlaySourceManager.shared.upsertSource(anime: anime, episode: ep, q); v.refresh()
                        }
                    })
                    s.addAction(UIAlertAction(title: "检测该地址", style: .default) { _ in
                        PlaySourceResolver.shared.detect(p) { good, ms, note in
                            let err = PlaybackError.unreachable(note)
                            vc.ax_alert(good ? "地址可用" : "地址失效",
                                        "\(ms)ms · \(note)\(good ? "" : "\n\n" + err.errorDescription! + "\n建议：" + err.recovery)")
                        }
                    })
                    s.addAction(UIAlertAction(title: "删除该线路", style: .destructive) { _ in
                        PlaySourceManager.shared.deleteSource(animeId: anime.id, episodeId: ep.id, playId: p.id)
                        v.refresh()
                    })
                    s.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let pp = s.popoverPresentationController { pp.sourceView = vc.view }
                    vc.present(s, animated: true)
                }
            }
        }
        v.onAdd = { vc in
            lineForm(vc, nil) { q in
                PlaySourceManager.shared.upsertSource(anime: anime, episode: ep, q); v.refresh()
            }
        }
        return v
    }

    private static func lineForm(_ vc: UIViewController, _ existing: PlayURL?,
                                 _ done: @escaping (PlayURL) -> Void) {
        let a = UIAlertController(title: existing == nil ? "新增备用线路" : "编辑线路",
                                  message: "填写你有权使用的 HLS(m3u8) 或 MP4 地址；同一集可添加多条备用线路，播放失败会自动切换。",
                                  preferredStyle: .alert)
        for f in ["线路名称", "播放地址 URL", "类型(hls/mp4)", "清晰度"] { a.addTextField { $0.placeholder = f } }
        if let e = existing, let fs = a.textFields {
            let vals = [e.name, e.url, e.type, e.quality]
            for i in 0..<min(fs.count, vals.count) { fs[i].text = vals[i] }
        }
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let fs = a.textFields ?? []
            func val(_ i: Int) -> String { fs.indices.contains(i) ? (fs[i].text ?? "").trimmingCharacters(in: .whitespaces) : "" }
            var p = existing ?? PlayURL()
            p.name = val(0).isEmpty ? "线路" : val(0)
            p.url = val(1)
            p.type = val(2).isEmpty ? (val(1).lowercased().contains(".m3u8") ? "hls" : "mp4") : val(2)
            p.quality = val(3).isEmpty ? "高清" : val(3)
            // 明确校验，保存时即给出错误而不是播放时才失败
            if !p.url.isEmpty, URL(string: p.url)?.scheme?.hasPrefix("http") != true {
                vc.ax_alert("地址格式无效", PlaybackError.unsupportedScheme(URL(string: p.url)?.scheme ?? "未知").errorDescription!
                            + "\n建议：" + PlaybackError.invalidURL(p.url).recovery)
                return
            }
            done(p)
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        vc.present(a, animated: true)
    }
}
