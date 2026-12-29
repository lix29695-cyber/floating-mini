import Foundation

// 内置内容源：只提供「默认分类基准」，不再提供任何动漫条目。
//
// 变更说明（第三轮）：用户明确要求「不要再使用 Big Buck Bunny 等测试视频冒充动漫」。
// 因此原先 6 个公开授权影片 / 官方 HLS 测试流构成的示范 Anime 数据已从内容库彻底移除，
// 首页、分类、搜索、排行、详情里不会出现任何测试视频条目。
// 那两条官方公开测试流仅作为「播放器链路自检样本」保留在 Playback 模块
// （PlaySourceManager.selfCheckSamples），明确标注非动漫、不与任何番剧剧集关联。
final class LocalContentSource: ContentSource {

    static let sourceId = "builtin-legal-demo"

    let config: SourceConfig

    init(config: SourceConfig) { self.config = config }

    func fetchCatalog(_ completion: @escaping (Result<CatalogPayload, Error>) -> Void) {
        completion(.success(Self.makePayload()))
    }

    func check(_ completion: @escaping (Bool, Int, String) -> Void) {
        completion(true, 0, "内置分类基准，始终可用")
    }

    static func defaultConfig() -> SourceConfig {
        SourceConfig(id: sourceId, name: "内置分类基准（不含内容）", kind: "builtin",
                     baseURL: "", apiKey: "", enabled: true, priority: 100,
                     lastStatus: "可用", lastChecked: ax_now(), latencyMs: 0)
    }

    // 动漫分类基准；可由后台管理自由增删改。刻意不含任何「测试流/开放影片」分类。
    static func defaultCategories() -> [AXCategory] {
        let names = ["日漫", "国漫", "热血", "恋爱", "悬疑", "冒险", "科幻", "治愈", "搞笑",
                     "奇幻", "日常", "剧情"]
        return names.enumerated().map { AXCategory(id: "cat-\($0.offset)", name: $0.element) }
    }

    static func makePayload() -> CatalogPayload {
        CatalogPayload(version: "1.0", updatedAt: ax_now(),
                       categories: defaultCategories(), animes: [])
    }
}
