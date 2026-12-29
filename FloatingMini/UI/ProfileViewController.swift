import UIKit

// 通用番剧列表（历史 / 收藏 / 追番共用）
final class AnimeListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let items: [(Anime, String)]
    private let tv = UITableView(frame: .zero, style: .insetGrouped)
    private let empty = UILabel()
    init(title: String, items: [(Anime, String)]) {
        self.items = items
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        empty.text = "这里还是空的"; empty.textColor = Theme.textDim
        empty.textAlignment = .center; empty.font = .systemFont(ofSize: 14)
        tv.backgroundView = empty; empty.isHidden = !items.isEmpty
        tv.dataSource = self; tv.delegate = self
        tv.register(BasicCell.self, forCellReuseIdentifier: BasicCell.reuse)
        view.addSubview(tv)
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); tv.frame = view.bounds }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: BasicCell.reuse, for: indexPath)
        let (a, sub) = items[indexPath.row]
        c.textLabel?.text = a.title
        c.detailTextLabel?.text = sub
        return c
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        navigationController?.pushViewController(DetailViewController(anime: items[indexPath.row].0), animated: true)
    }
}

// 个人中心：观看历史、收藏、追番 + 内容源管理 / 后台管理入口
final class ProfileViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let tv = UITableView(frame: .zero, style: .insetGrouped)
    private let headers = ["我的记录", "内容与管理", "关于"]
    private let rows: [[String]] = [
        ["观看历史", "我的收藏", "追番记录"],
        ["内容源管理", "后台管理系统", "批量更新数据", "检测失效内容源", "播放源管理"],
        ["数据统计与说明", "清空观看历史"]
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        tv.dataSource = self; tv.delegate = self
        tv.register(BasicCell.self, forCellReuseIdentifier: BasicCell.reuse)
        view.addSubview(tv)
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); tv.frame = view.bounds }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); tv.reloadData() }

    func numberOfSections(in tableView: UITableView) -> Int { headers.count }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { headers[section] }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows[section].count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: BasicCell.reuse, for: indexPath)
        c.textLabel?.text = rows[indexPath.section][indexPath.row]
        let p = CMSProvider.shared, u = UserStore.shared
        switch (indexPath.section, indexPath.row) {
        case (0, 0): c.detailTextLabel?.text = "\(u.history.count) 条记录"
        case (0, 1): c.detailTextLabel?.text = "\(u.favorites.count) 部"
        case (0, 2): c.detailTextLabel?.text = "\(u.followed.count) 部"
        case (1, 0): c.detailTextLabel?.text = "\(SourceManager.shared.sources.count) 个源（运行时可增删，无需重编译）"
        case (1, 2): c.detailTextLabel?.text = "从远程源重新拉取"
        case (1, 3): c.detailTextLabel?.text = "真实网络探测"
        case (1, 4): c.detailTextLabel?.text = "\(PlaySourceManager.shared.providers().count) 个播放源 · \(PlaySourceManager.shared.allSources().count) 条线路"
        case (2, 0): c.detailTextLabel?.text = "\(p.allAnimes().count) 部番剧 / \(p.categories().count) 个分类"
        default: c.detailTextLabel?.text = nil
        }
        return c
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let u = UserStore.shared, p = CMSProvider.shared
        switch (indexPath.section, indexPath.row) {
        case (0, 0):
            let items = u.history.compactMap { h -> (Anime, String)? in
                guard let a = p.anime(id: h.animeId) else { return nil }
                return (a, "\(h.episodeTitle) · 续播 \(Int(h.progress))s · \(h.updatedAt)")
            }
            navigationController?.pushViewController(AnimeListViewController(title: "观看历史", items: items), animated: true)
        case (0, 1):
            let items = u.favorites.compactMap { id -> (Anime, String)? in
                guard let a = p.anime(id: id) else { return nil }; return (a, a.categories.joined(separator: " / "))
            }
            navigationController?.pushViewController(AnimeListViewController(title: "我的收藏", items: items), animated: true)
        case (0, 2):
            let items = u.followed.compactMap { id -> (Anime, String)? in
                guard let a = p.anime(id: id) else { return nil }; return (a, a.status + " · 更新 " + a.updatedAt)
            }
            navigationController?.pushViewController(AnimeListViewController(title: "追番记录", items: items), animated: true)
        case (1, 0): navigationController?.pushViewController(SourceManageViewController(), animated: true)
        case (1, 1): navigationController?.pushViewController(AdminViewController(), animated: true)
        case (1, 2): batchUpdate()
        case (1, 3): checkSources()
        case (1, 4): navigationController?.pushViewController(PlaySourceManageViewController(), animated: true)
        case (2, 0):
            ax_alert("关于本 App",
                "三模块架构：CMS 内容系统 / 播放源系统 / AVPlayer 播放器。\n\n" +
                "当前内容库：\(p.allAnimes().count) 部、\(p.categories().count) 个分类、\(SourceManager.shared.sources.count) 个内容源。\n\n" +
                "内容库由 AniList / Kitsu 真实元数据契约构成，不含任何测试视频条目。真实播放地址由独立的「播放源管理」模块按番剧/剧集绑定（支持多备用线路、授权订阅与正版平台接口预留）；请接入你有权使用的 CMS 与视频服务，全程无需重新编译 IPA。")
        case (2, 1):
            let a = UIAlertController(title: "清空观看历史", message: "将删除全部历史与进度记忆", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "清空", style: .destructive) { [weak self] _ in
                UserStore.shared.clearHistory(); self?.tv.reloadData()
            })
            a.addAction(UIAlertAction(title: "取消", style: .cancel))
            present(a, animated: true)
        default: break
        }
    }

    private func batchUpdate() {
        CMSProvider.shared.refresh { [weak self] n, logs in
            self?.ax_alert("更新完成", "成功 \(n) 个源\n" + logs.joined(separator: "\n"))
            self?.tv.reloadData()
        }
    }
    private func checkSources() {
        var report: [String] = []
        SourceManager.shared.checkAll(progress: { _, _, msg in report.append(msg) }) { [weak self] in
            self?.ax_alert("失效检测完成", report.joined(separator: "\n"))
        }
    }
}
