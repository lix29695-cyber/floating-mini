import UIKit

// ============================================================================
// 后台管理系统（App 内本地管理台）
// 管理：分类 / 动漫信息 / 剧集 / 内容源 / 播放地址 / 批量更新 / 失效检测
// 所有改动真实写入持久化库并立即反映到前台 UI。
// ============================================================================

struct AdminItem {
    let title: String
    let subtitle: String
    let action: (AdminListViewController) -> Void
}

// 通用层级列表：所有管理页共用，靠 reloadItems 动态重建数据
class AdminListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    let titleText: String
    var items: [AdminItem]
    var onAdd: ((AdminListViewController) -> Void)?
    var reloadItems: ((AdminListViewController) -> [AdminItem])?
    private let tv = UITableView(frame: .zero, style: .insetGrouped)

    init(title: String, items: [AdminItem]) {
        self.titleText = title; self.items = items
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        if onAdd != nil {
            navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add,
                                                                target: self, action: #selector(addTapped))
        }
        tv.dataSource = self; tv.delegate = self
        tv.register(BasicCell.self, forCellReuseIdentifier: BasicCell.reuse)
        view.addSubview(tv)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: .axDataChanged, object: nil)
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); refresh() }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); tv.frame = view.bounds }
    @objc func refresh() {
        if let r = reloadItems { items = r(self) }
        tv.reloadData()
    }
    @objc private func addTapped() { onAdd?(self) }
    func push(_ vc: UIViewController) { navigationController?.pushViewController(vc, animated: true) }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "\(titleText) · \(items.count) 项"
    }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: BasicCell.reuse, for: indexPath)
        c.textLabel?.text = items[indexPath.row].title
        c.detailTextLabel?.text = items[indexPath.row].subtitle
        return c
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        items[indexPath.row].action(self)
    }
}

// 全屏文本输入/查看（用于批量导入 JSON、导出查看）
final class TextViewController: UIViewController {
    private let textView = UITextView()
    var onSave: ((String) -> Void)?
    init(title: String, text: String, editable: Bool) {
        super.init(nibName: nil, bundle: nil)
        self.title = title
        textView.text = text
        textView.isEditable = editable
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        textView.backgroundColor = Theme.card
        textView.textColor = Theme.text
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.frame = view.bounds
        textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        view.addSubview(textView)
        if onSave != nil {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "导入", style: .done,
                                                                target: self, action: #selector(save))
        } else {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "复制", style: .plain,
                                                                target: self, action: #selector(copyText))
        }
    }
    @objc private func save() { onSave?(textView.text ?? ""); navigationController?.popViewController(animated: true) }
    @objc private func copyText() { UIPasteboard.general.string = textView.text; ax_alert("已复制", "配置 JSON 已复制到剪贴板") }
}

// MARK: - 后台管理根
final class AdminViewController: AdminListViewController {
    init() { super.init(title: "后台管理系统", items: []) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        reloadItems = { _ in AdminViewController.rootItems() }
        super.viewDidLoad()
    }

    private static func rootItems() -> [AdminItem] {
        let p = CMSProvider.shared
        return [
            AdminItem(title: "📚 管理分类", subtitle: "\(p.categories().count) 个分类（内置默认 + 自定义）") { vc in
                vc.push(categoryManage()) },
            AdminItem(title: "🎬 管理动漫信息", subtitle: "\(p.localAnimes.count) 部本地录入 / 共 \(p.allAnimes().count) 部") { vc in
                vc.push(animeManage()) },
            AdminItem(title: "📺 管理剧集", subtitle: "按番剧维护剧集列表") { vc in
                vc.push(animePicker(purpose: .episodes)) },
            AdminItem(title: "🎞 播放源管理（独立模块）", subtitle: "多个合法播放源 / 授权接口 / 剧集地址绑定 / 备用线路") { vc in
                vc.push(PlaySourceManageViewController()) },
            AdminItem(title: "🔗 管理播放地址", subtitle: "按番剧/剧集维护 m3u8、mp4 线路") { vc in
                vc.push(PlaySourceManageViewController()) },
            AdminItem(title: "🌐 管理内容源", subtitle: "\(SourceManager.shared.sources.count) 个源 · 运行时可增删") { vc in
                vc.push(SourceManageViewController()) },
            AdminItem(title: "⬇️ 批量更新 / 导入 JSON", subtitle: "粘贴标准 catalog.json 批量写入") { vc in
                let t = TextViewController(title: "粘贴 JSON", text: "", editable: true)
                t.onSave = { text in
                    switch p.importJSON(text) {
                    case .success(let n): vc.ax_alert("导入成功", "写入 \(n) 部番剧")
                    case .failure(let e): vc.ax_alert("导入失败", e.localizedDescription)
                    }
                }
                vc.push(t) },
            AdminItem(title: "🔄 从远程源批量更新", subtitle: "重新拉取所有启用源的 catalog.json") { vc in
                p.refresh { n, logs in vc.ax_alert("更新完成", "成功 \(n) 个源\n" + logs.joined(separator: "\n")) }
            },
            AdminItem(title: "📤 导出当前库 JSON", subtitle: "导出全部番剧/分类/剧集/播放地址") { vc in
                vc.push(TextViewController(title: "导出 JSON", text: p.exportJSON(), editable: false))
            },
            AdminItem(title: "🩺 检测失效内容源", subtitle: "真实网络探测全部内容源") { vc in
                var report: [String] = []
                SourceManager.shared.checkAll(progress: { _, _, m in report.append(m) }) {
                    vc.ax_alert("检测完成", report.joined(separator: "\n"))
                }
            },
            AdminItem(title: "🩺 检测全部播放地址", subtitle: "真实网络探测独立播放源模块中的所有线路") { vc in
                let m = PlaySourceManager.shared
                vc.ax_alert("地址检测", "正在检测 \(m.allSources().count) 个播放地址…")
                m.checkAllSources { r in
                    let ok = r.filter { $0.1 }.count
                    let detail = r.prefix(20).map { "\($0.1 ? "✅" : "❌") \($0.0.name) \($0.3)" }.joined(separator: "\n")
                    vc.ax_alert("检测完成", "可用 \(ok)/\(r.count)\n" + detail)
                }
            }
        ]
    }

    // MARK: 分类管理
    private static func categoryManage() -> AdminListViewController {
        let v = AdminListViewController(title: "管理分类", items: [])
        v.reloadItems = { _ in
            var arr = LocalContentSource.defaultCategories().map { c in
                AdminItem(title: "🔒 " + c.name, subtitle: "内置默认分类（只读）") { vc in
                    vc.ax_alert("说明", "内置默认分类由 App 提供；要自定义分类请用右上角「+」，自定义分类可编辑/删除。")
                }
            }
            for c in CMSProvider.shared.localCategories {
                arr.append(AdminItem(title: c.name, subtitle: "自定义分类 · \(c.id)") { vc in
                    let a = UIAlertController(title: c.name, message: nil, preferredStyle: .actionSheet)
                    a.addAction(UIAlertAction(title: "重命名", style: .default) { _ in
                        formText(vc, "重命名分类", c.name) { name in
                            var x = c; x.name = name; CMSProvider.shared.upsertCategory(x); v.refresh()
                        }
                    })
                    a.addAction(UIAlertAction(title: "删除", style: .destructive) { _ in
                        CMSProvider.shared.deleteCategory(id: c.id); v.refresh()
                    })
                    a.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let p = a.popoverPresentationController { p.sourceView = vc.view }
                    vc.present(a, animated: true)
                })
            }
            return arr
        }
        v.onAdd = { vc in
            formText(vc, "新增分类", "") { name in
                CMSProvider.shared.upsertCategory(AXCategory(name: name)); v.refresh()
            }
        }
        return v
    }

    // MARK: 动漫管理
    private static func animeManage() -> AdminListViewController {
        let v = AdminListViewController(title: "管理动漫信息", items: [])
        v.reloadItems = { _ in
            CMSProvider.shared.localAnimes.map { a in
                AdminItem(title: a.title, subtitle: "\(a.area) · \(a.categories.joined(separator: "/")) · \(a.episodes.count) 集") { vc in
                    let s = UIAlertController(title: a.title, message: nil, preferredStyle: .actionSheet)
                    s.addAction(UIAlertAction(title: "编辑信息", style: .default) { _ in animeForm(vc, a) { v.refresh() } })
                    s.addAction(UIAlertAction(title: "管理该剧剧集", style: .default) { _ in vc.push(episodeManage(a.id)) })
                    s.addAction(UIAlertAction(title: "删除该番剧", style: .destructive) { _ in
                        CMSProvider.shared.deleteAnime(id: a.id); v.refresh()
                    })
                    s.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let p = s.popoverPresentationController { p.sourceView = vc.view }
                    vc.present(s, animated: true)
                }
            }
        }
        v.onAdd = { vc in animeForm(vc, nil) { v.refresh() } }
        return v
    }

    private static func animeForm(_ vc: UIViewController, _ existing: Anime?, _ done: @escaping () -> Void) {
        let a = UIAlertController(title: existing == nil ? "新增番剧" : "编辑番剧", message: nil, preferredStyle: .alert)
        let fields = ["标题", "副标题", "分类(逗号分隔)", "地区", "年份", "状态", "评分", "简介", "封面URL"]
        for f in fields { a.addTextField { $0.placeholder = f } }
        if let e = existing, let fs = a.textFields {
            let vals = [e.title, e.subtitle, e.categories.joined(separator: ","), e.area, e.year, e.status,
                        String(format: "%.1f", e.score), e.summary, e.coverURL]
            for i in 0..<min(fs.count, vals.count) { fs[i].text = vals[i] }
        }
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let fs = a.textFields ?? []
            func val(_ i: Int) -> String { fs.indices.contains(i) ? (fs[i].text ?? "") : "" }
            var x = existing ?? Anime()
            x.title = val(0).isEmpty ? x.title : val(0)
            x.subtitle = val(1); x.area = val(3); x.year = val(4)
            x.status = val(5).isEmpty ? "连载中" : val(5)
            x.score = Double(val(6)) ?? x.score
            x.summary = val(7); x.coverURL = val(8)
            x.categories = val(2).split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if x.updatedAt.isEmpty { x.updatedAt = String(ax_now().prefix(10)) }
            CMSProvider.shared.upsertAnime(x)
            done()
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        vc.present(a, animated: true)
    }

    // MARK: 选择番剧（用于剧集/播放地址管理）
    private enum Purpose { case episodes, playURLs }
    private static func animePicker(purpose: Purpose) -> AdminListViewController {
        let v = AdminListViewController(title: purpose == .episodes ? "选择番剧 · 管理剧集" : "选择番剧 · 播放地址", items: [])
        v.reloadItems = { _ in
            CMSProvider.shared.allAnimes().map { a in
                AdminItem(title: a.title, subtitle: "\(a.episodes.count) 集 · \(a.categories.joined(separator: "/"))") { vc in
                    if purpose == .episodes { vc.push(episodeManage(a.id)) }
                    else { vc.push(episodePickerForURLs(a.id)) }
                }
            }
        }
        return v
    }

    // MARK: 剧集管理
    private static func episodeManage(_ animeId: String) -> AdminListViewController {
        let v = AdminListViewController(title: "管理剧集", items: [])
        v.reloadItems = { _ in
            guard let a = CMSProvider.shared.anime(id: animeId) else { return [] }
            return a.episodes.map { e in
                AdminItem(title: "第 \(e.index) 集 · \(e.title)", subtitle: "\(e.sources.count) 条播放线路") { vc in
                    let s = UIAlertController(title: e.title, message: nil, preferredStyle: .actionSheet)
                    s.addAction(UIAlertAction(title: "管理播放地址", style: .default) { _ in
                        vc.push(playURLManage(animeId, e.id)) })
                    s.addAction(UIAlertAction(title: "修改标题", style: .default) { _ in
                        formText(vc, "剧集标题", e.title) { t in
                            var x = e; x.title = t; CMSProvider.shared.upsertEpisode(animeId: animeId, x); v.refresh()
                        }
                    })
                    s.addAction(UIAlertAction(title: "删除该集", style: .destructive) { _ in
                        CMSProvider.shared.deleteEpisode(animeId: animeId, epId: e.id); v.refresh()
                    })
                    s.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let p = s.popoverPresentationController { p.sourceView = vc.view }
                    vc.present(s, animated: true)
                }
            }
        }
        v.onAdd = { vc in
            guard let a = CMSProvider.shared.anime(id: animeId) else { return }
            formText(vc, "新增剧集标题", "第 \(a.episodes.count + 1) 集") { t in
                let e = AXEpisode(index: a.episodes.count + 1, title: t,
                                  sources: [PlayURL(name: "默认线路", url: "", type: "hls")])
                CMSProvider.shared.upsertEpisode(animeId: animeId, e); v.refresh()
            }
        }
        return v
    }

    private static func episodePickerForURLs(_ animeId: String) -> AdminListViewController {
        let v = AdminListViewController(title: "选择剧集", items: [])
        v.reloadItems = { _ in
            guard let a = CMSProvider.shared.anime(id: animeId) else { return [] }
            return a.episodes.map { e in
                AdminItem(title: "第 \(e.index) 集 · \(e.title)", subtitle: "\(e.sources.count) 条线路") { vc in
                    vc.push(playURLManage(animeId, e.id))
                }
            }
        }
        return v
    }

    // MARK: 播放地址管理
    private static func playURLManage(_ animeId: String, _ epId: String) -> AdminListViewController {
        let v = AdminListViewController(title: "管理播放地址", items: [])
        func eps() -> [PlayURL] {
            CMSProvider.shared.anime(id: animeId)?.episodes.first(where: { $0.id == epId })?.sources ?? []
        }
        v.reloadItems = { _ in
            eps().map { p in
                AdminItem(title: p.name + " · " + p.quality, subtitle: p.url.isEmpty ? "（未填地址）" : p.url) { vc in
                    let s = UIAlertController(title: p.name, message: nil, preferredStyle: .actionSheet)
                    s.addAction(UIAlertAction(title: "编辑", style: .default) { _ in playURLForm(vc, p) { _ in v.refresh() } })
                    s.addAction(UIAlertAction(title: "检测该地址", style: .default) { _ in
                        PlaySourceResolver.shared.detect(p) { ok, ms, note in
                            vc.ax_alert("检测结果", "\(ok ? "可用" : "失效") · \(ms)ms\n\(note)")
                        }
                    })
                    s.addAction(UIAlertAction(title: "删除", style: .destructive) { _ in
                        CMSProvider.shared.deletePlayURL(animeId: animeId, epId: epId, playId: p.id); v.refresh()
                    })
                    s.addAction(UIAlertAction(title: "取消", style: .cancel))
                    if let pp = s.popoverPresentationController { pp.sourceView = vc.view }
                    vc.present(s, animated: true)
                }
            }
        }
        v.onAdd = { vc in
            playURLForm(vc, nil) { p in
                CMSProvider.shared.upsertPlayURL(animeId: animeId, epId: epId, p); v.refresh()
            }
        }
        return v
    }

    private static func playURLForm(_ vc: UIViewController, _ existing: PlayURL?, _ done: @escaping (PlayURL) -> Void) {
        let a = UIAlertController(title: existing == nil ? "新增播放地址" : "编辑播放地址", message: "支持 HLS(m3u8) 与 MP4", preferredStyle: .alert)
        for f in ["线路名称", "播放地址 URL", "类型(hls/mp4)", "清晰度"] { a.addTextField { $0.placeholder = f } }
        if let e = existing, let fs = a.textFields {
            let vals = [e.name, e.url, e.type, e.quality]
            for i in 0..<min(fs.count, vals.count) { fs[i].text = vals[i] }
        }
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let fs = a.textFields ?? []
            func val(_ i: Int) -> String { fs.indices.contains(i) ? (fs[i].text ?? "") : "" }
            var p = existing ?? PlayURL()
            p.name = val(0).isEmpty ? "线路" : val(0)
            p.url = val(1)
            p.type = val(2).isEmpty ? "hls" : val(2)
            p.quality = val(3).isEmpty ? "高清" : val(3)
            done(p)
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        vc.present(a, animated: true)
    }

    private static func formText(_ vc: UIViewController, _ title: String, _ initial: String,
                                 _ done: @escaping (String) -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addTextField { $0.text = initial }
        a.addAction(UIAlertAction(title: "保存", style: .default) { _ in
            let t = a.textFields?.first?.text?.trimmingCharacters(in: .whitespaces) ?? ""
            if !t.isEmpty { done(t) }
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        vc.present(a, animated: true)
    }
}
