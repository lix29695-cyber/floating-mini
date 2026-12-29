import Foundation

// CMS 内容系统 · 可插拔内容源协议。
// 任何符合协议的实现都能被 CMSProvider 聚合，模块之间仅通过此协议与 CatalogPayload 耦合。
protocol ContentSource {
    var config: SourceConfig { get }
    func fetchCatalog(_ completion: @escaping (Result<CatalogPayload, Error>) -> Void)
    func check(_ completion: @escaping (_ ok: Bool, _ latencyMs: Int, _ note: String) -> Void)
}

enum AXError: LocalizedError {
    case invalidURL
    case badResponse(Int)
    case emptyData
    case decode(String)
    case unsupported

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "地址格式无效"
        case .badResponse(let c): return "服务器返回 \(c)"
        case .emptyData: return "无数据返回"
        case .decode(let s): return "数据解析失败：\(s)"
        case .unsupported: return "该内容源不支持此操作"
        }
    }
}

func ax_now() -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm"
    f.locale = Locale(identifier: "zh_CN")
    return f.string(from: Date())
}
