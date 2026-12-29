import UIKit

// 内容源管理：增 / 删 / 改 / 启停切换 / 失效检测。全部运行时生效，无需重新编译 IPA。
final class SourceManageViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let tv = UITableView(frame: .zero, style: .insetGrouped)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .add,
                                                            target: self, action: #selector(addSource))
        tv.dataSource = self; tv.delegate = self
        tv.register(BasicCell.self, forCellReuseIdentifier: BasicCell.reuse)
        view.addSubview(tv)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: .axDataChanged, object: nil)
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); tv.frame = view.bounds }
    @objc private func refresh() { tv.reloadData() }

    func numberOfSections(in tableView: UITableView) -> Int { 2 }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "已配置内容源（\(SourceManager.shared.sources.count)）" : "操作"
    }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? SourceManager.shared.sources.count : 2
    }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: BasicCell.reuse, for: indexPath)
        if indexPath.section == 0 {
            let s = SourceManager.shared.sources[indexPath.row]
            let kind: String
            switch s.kind {
            case "builtin": kind = "内置分类基准"
            case "remote":  kind = "远程 CMS 契约"
            case "anilist": kind = "真实 API 直连"
            default:        kind = "本地录入"
            }
            c.textLabel?.text = (s.enabled ? "● " : "○ ") + s.name + "  [\(kind)]"
            c.detailTextLabel?.text = "状态 \(s.lastStatus) · \(s.latencyMs)ms · 优先级 \(s.priority)\n" +
                                      (s.baseURL.isEmpty ? "内置数据" : s.baseURL) + " · 检测于 " + s.lastChecked
            c.accessoryType = .disclosureIndicator
        } else {
            c.textLabel?.text = indexPath.row == 0 ? "检测全部内容源" : "批量更新（拉取最新数据）"
            c.detailTextLabel?.text = indexPath.row == 0 ? "真实网络探测可达性与延迟" : "从所有启用源重新抓取 catalog.json"
            c.accessoryType = .none
        }
        return c
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            if indexPath.row == 0 { checkAll() } else { batch() }
            return
        }
        let s = SourceManager.shared.sources[indexPath.row]
        let a = UIAlertController(title: s.name, message: "内容源操作", preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "编辑", style: .default) { [weak self] _ in self?.edit(s) })
        a.addAction(UIAlertAction(title: s.enabled ? "停用该源" : "启用该源", style: .default) { [weak self] _ in
            SourceManager.shared.toggle(id: s.id); self?.tv.reloadData()
        })
        a.addAction(UIAlertAction(title: "单独检测此源", style: .default) { [weak self] _ in
            let src: ContentSource?
            switch s.kind {
            case "remote":  src = RemoteContentSource(config: s)
            case "builtin": src = LocalContentSource(config: s)
            case "anilist": src = AniListContentSource(config: s)
            default:        src = nil
            }
            guard let src = src else { self?.ax_alert("提示", "本地录入源无需网络检测"); return }
            src.check { ok, ms, note in
                SourceManager.shared.setStatus(id: s.id, status: ok ? "可用" : "失效", note: note, latency: ms)
                self?.ax_alert("检测结果", "\(ok ? "可用" : "失效") · \(ms)ms\n\(note)")
                self?.tv.reloadData()
            }
        })
        if s.id != LocalContentSource.sourceId {
            a.addAction(UIAlertAction(title: "删除该源", style: .destructive) { [weak self] _ in
                SourceManager.shared.remove(id: s.id); self?.tv.reloadData()
            })
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let p = a.popoverPresentationController {
            p.sourceView = tableView.cellForRow(at: indexPath); p.sourceRect = tableView.cellForRow(at: indexPath)?.bounds ?? .zero
        }
        present(a, animated: true)
    }

    // MARK: - 添加 / 编辑
    @objc private func addSource() {
        let kindPicker = UIAlertController(title: "内容源类型", message: nil, preferredStyle: .actionSheet)
        kindPicker.addAction(UIAlertAction(title: "远程 CMS（标准 JSON 接口）", style: .default) { [weak self] _ in
            self?.form(nil, kind: "remote")
        })
        kindPicker.addAction(UIAlertAction(title: "AniList 实时 API（真实元数据直连）", style: .default) { [weak self] _ in
            self?.form(nil, kind: "anilist")
        })
        kindPicker.addAction(UIAlertAction(title: "本地录入源（离线库标记）", style: .default) { [weak self] _ in
            self?.form(nil, kind: "local")
        })
        kindPicker.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let p = kindPicker.popoverPresentationController {
            p.barButtonItem = navigationItem.rightBarButtonItem
        }
        present(kindPicker, animated: true)
    }
    private func edit(_ s: SourceConfig) { form(s, kind: s.kind) }

    private func form(_ existing: SourceConfig?, kind: String) {
        let a = UIAlertController(title: existing == nil ? "添加内容源" : "编辑内容源",
                                  message: kind == "remote"
                                    ? "远程源需提供 {baseURL}，App 会请求 {baseURL}/catalog.json"
                                    : (kind == "anilist"
                                       ? "直连公开 AniList GraphQL 元数据 API，实时拉取真实动漫信息"
                                       : "本地录入源用于标记离线库，数据由后台管理系统维护"),
                                  preferredStyle: .alert)
        a.addTextField { t in t.placeholder = "名称"; t.text = existing?.name }
        if kind == "remote" {
            a.addTextField { t in t.placeholder = "https://你的服务/catalog.json 或根地址"; t.text = existing?.baseURL; t.keyboardType = .URL }
            a.addTextField { t in t.placeholder = "可选 API Key（Bearer）"; t.text = existing?.apiKey }
        }
        a.addTextField { t in t.placeholder = "优先级（数字越大越靠前）"; t.text = "\(existing?.priority ?? 10)"; t.keyboardType = .numberPad }
        a.addAction(UIAlertAction(title: "保存", style: .default) { [weak self] _ in
            let fs = a.textFields ?? []
            let name = fs[0].text?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !name.isEmpty else { self?.ax_alert("提示", "名称不能为空"); return }
            let url = kind == "remote" ? (fs[1].text ?? "")
                : (kind == "anilist" ? "https://graphql.anilist.co" : (existing?.baseURL ?? ""))
            let key = kind == "remote" ? (fs[2].text ?? "") : (existing?.apiKey ?? "")
            let pri = Int(fs.last?.text ?? "") ?? 10
            if let ex = existing {
                var c = ex; c.name = name; c.baseURL = url; c.apiKey = key; c.priority = pri
                SourceManager.shared.update(c)
            } else {
                SourceManager.shared.add(name: name, kind: kind, baseURL: url, apiKey: key, priority: pri)
            }
            self?.tv.reloadData()
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(a, animated: true)
    }

    private func checkAll() {
        var report: [String] = []
        SourceManager.shared.checkAll(progress: { _, _, m in report.append(m) }) { [weak self] in
            self?.ax_alert("检测完成", report.joined(separator: "\n")); self?.tv.reloadData()
        }
    }
    private func batch() {
        CMSProvider.shared.refresh { [weak self] n, logs in
            self?.ax_alert("更新完成", "成功 \(n) 个源\n" + logs.joined(separator: "\n")); self?.tv.reloadData()
        }
    }
}
