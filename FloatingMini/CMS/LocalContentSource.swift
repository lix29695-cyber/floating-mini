import Foundation

// 内置内容源：公开授权 / 官方测试流示范数据集。
// 所有播放地址均为实测可直连（HTTP 200/206，HLS m3u8）的合法公开流：
//   - Big Buck Bunny / Tears of Steel：Blender 基金会 Creative Commons 开放电影
//   - Apple / Mux / Unified Streaming / Akamai：官方公开 HLS 测试流
// 不含任何盗版采集、VIP 解析或未授权内容。它是"真实可播"的锚点数据，不是 UI 假数据。
final class LocalContentSource: ContentSource {

    static let sourceId = "builtin-legal-demo"

    let config: SourceConfig

    init(config: SourceConfig) { self.config = config }

    func fetchCatalog(_ completion: @escaping (Result<CatalogPayload, Error>) -> Void) {
        completion(.success(Self.makePayload()))
    }

    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        completion(true, 0, "内置数据，始终可用")
    }

    static func defaultConfig() -> SourceConfig {
        SourceConfig(id: sourceId, name: "公开授权影片（真实可播）", kind: "builtin",
                     baseURL: "", apiKey: "", enabled: true, priority: 100,
                     lastStatus: "可用", lastChecked: ax_now(), latencyMs: 0)
    }

    // 分类（用户要求的日漫/国漫/热血/恋爱/悬疑/冒险等，后续可由后台管理增删改）
    static func defaultCategories() -> [AXCategory] {
        let names = ["日漫", "国漫", "热血", "恋爱", "悬疑", "冒险", "科幻", "治愈", "搞笑",
                     "奇幻", "日常", "剧情", "公开授权影片", "官方测试流"]
        return names.enumerated().map { AXCategory(id: "cat-\($0.offset)", name: $0.element) }
    }

    private static func line(_ name: String, _ url: String, _ quality: String = "高清") -> PlayURL {
        PlayURL(name: name, url: url, type: "hls", quality: quality)
    }

    static func makePayload() -> CatalogPayload {
        let apple = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
        let bunny = "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"
        let tears = "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"
        let muxTest = "https://test-streams.mux.dev/test_001/stream.m3u8"
        let muxLive = "https://stream.mux.com/v69RSHhFelSm4701snP22dYz2jICy4E4FUyk02rW4gxRM.m3u8"
        let akamai = "https://cph-p2p-msl.akamaized.net/hls/live/2000341/test/master.m3u8"

        func ep(_ n: Int, _ title: String, main: PlayURL, backup: PlayURL? = nil) -> AXEpisode {
            var s = [main]
            if let b = backup { s.append(b) }
            return AXEpisode(index: n, title: title, sources: s)
        }

        let a1 = Anime(
            id: "demo-bunny", title: "Big Buck Bunny", subtitle: "大雄兔 · 开放动画电影",
            coverURL: "",
            summary: "Blender 基金会出品的开源 3D 动画短片，以 Creative Commons 授权公开发布。一只温和的大兔子与三只调皮小动物的森林故事，画面精致、配乐轻快，是开源动画的里程碑之作。本条为公开授权示范内容，用于验证 CMS 数据、剧集与 AVPlayer 全链路。",
            categories: ["公开授权影片", "开放动画"], area: "欧美",
            year: "2008", status: "已完结", score: 9.2,
            updatedAt: "2026-12-20", tags: ["CC 授权", "开源动画", "3D"],
            hot: 9800,
            episodes: [
                ep(1, "正片 · 完整版", main: line("Mux 公开线路", bunny, "高清"),
                   backup: line("备用 · Apple 官方测试流", apple, "标清")),
                ep(2, "备用线路演示", main: line("Mux 测试频道", muxTest),
                   backup: line("备用 · 统一流媒体演示", tears))
            ], sourceId: sourceId)

        let a2 = Anime(
            id: "demo-tears", title: "Tears of Steel", subtitle: "钢之泪 · 开放科幻短片",
            coverURL: "",
            summary: "Blender 基金会开放电影项目作品，真人实拍与 CGI 结合的科幻短片，Creative Commons 授权。以未来阿姆斯特丹为背景讲述机器人与人类的故事，是检验 HLS 多码率与高清播放的优质公开素材。",
            categories: ["公开授权影片", "开放科幻"], area: "欧美",
            year: "2012", status: "已完结", score: 8.9,
            updatedAt: "2026-12-22", tags: ["CC 授权", "科幻", "开放电影"],
            hot: 8700,
            episodes: [
                ep(1, "正片 · 完整版", main: line("Unified Streaming 公开线路", tears, "蓝光"),
                   backup: line("备用 · Mux 演示流", muxLive))
            ], sourceId: sourceId)

        let a3 = Anime(
            id: "demo-apple", title: "Apple 官方 HLS 测试流", subtitle: "多码率自适应演示",
            coverURL: "",
            summary: "Apple 官方公开的 HLS fMP4 高级示例流（BipBop），提供多码率、多字幕与多音轨，用于验证 AVPlayer 的自适应码率切换、HLS 解析与全屏播放能力。官方公开测试资源。",
            categories: ["官方测试流"], area: "官方测试",
            year: "2026", status: "连载中", score: 8.5,
            updatedAt: "2026-12-26", tags: ["HLS", "官方测试", "多码率"],
            hot: 7600,
            episodes: [
                ep(1, "多码率自适应", main: line("Apple 官方主线路", apple, "自适应"),
                   backup: line("备用 · Mux 测试频道", muxTest))
            ], sourceId: sourceId)

        let a4 = Anime(
            id: "demo-muxlive", title: "Mux 演示直播流", subtitle: "公开 HLS 直播",
            coverURL: "",
            summary: "Mux 官方公开的点播/直播演示 HLS 流，用于验证直播型 m3u8 的播放、缓冲与进度处理。官方公开测试资源。",
            categories: ["官方测试流"], area: "官方测试",
            year: "2026", status: "连载中", score: 8.0,
            updatedAt: "2026-12-25", tags: ["HLS", "直播", "官方测试"],
            hot: 6400,
            episodes: [ep(1, "直播信号", main: line("Mux 公开线路", muxLive, "高清"),
                          backup: line("备用 · Akamai 测试直播", akamai))],
            sourceId: sourceId)

        let a5 = Anime(
            id: "demo-muxtest", title: "Mux 公开测试频道", subtitle: "HLS 多码率样例",
            coverURL: "",
            summary: "Mux 官方公开的标准 HLS 测试频道（test_001），提供多码率变体列表，适合验证选集、倍速与播放失败后的备用来源切换逻辑。官方公开测试资源。",
            categories: ["官方测试流"], area: "官方测试",
            year: "2026", status: "连载中", score: 7.8,
            updatedAt: "2026-12-24", tags: ["HLS", "官方测试"],
            hot: 5900,
            episodes: [ep(1, "测试频道", main: line("Mux test_001", muxTest),
                          backup: line("备用 · Apple 官方流", apple))],
            sourceId: sourceId)

        let a6 = Anime(
            id: "demo-akamai", title: "Akamai 公开测试直播", subtitle: "CDN 直播样例",
            coverURL: "",
            summary: "Akamai 公开 HLS 直播测试流，用于验证 CDN 分发型直播源的可达性检测与播放。官方公开测试资源。",
            categories: ["官方测试流"], area: "官方测试",
            year: "2026", status: "连载中", score: 7.5,
            updatedAt: "2026-12-23", tags: ["HLS", "直播", "CDN"],
            hot: 5200,
            episodes: [ep(1, "直播信号", main: line("Akamai 主线路", akamai),
                          backup: line("备用 · Mux 演示流", muxLive))],
            sourceId: sourceId)

        return CatalogPayload(version: "1.0", updatedAt: "2026-12-26",
                              categories: defaultCategories(),
                              animes: [a1, a2, a3, a4, a5, a6])
    }
}
