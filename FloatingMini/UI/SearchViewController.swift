import UIKit

// 搜索：支持动漫名称 / 副标题 / 简介 / 标签 / 分类关键词实时检索
final class SearchViewController: UIViewController, UISearchBarDelegate, UITableViewDataSource, UITableViewDelegate {

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let emptyLabel = UILabel()
    private var results: [Anime] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        searchBar.delegate = self
        searchBar.placeholder = "搜索动漫名称、标签或分类"
        searchBar.barStyle = .black
        searchBar.tintColor = Theme.accent
        searchBar.searchTextField.textColor = Theme.text
        searchBar.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: 56)
        tableView.tableHeaderView = searchBar

        emptyLabel.text = "输入关键词搜索动漫\n支持名称、简介、标签与分类"
        emptyLabel.textColor = Theme.textDim
        emptyLabel.font = .systemFont(ofSize: 14)
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center

        tableView.dataSource = self; tableView.delegate = self
        tableView.register(BasicCell.self, forCellReuseIdentifier: BasicCell.reuse)
        tableView.backgroundView = emptyLabel
        view.addSubview(tableView)
        NotificationCenter.default.addObserver(self, selector: #selector(doSearch),
                                               name: .axDataChanged, object: nil)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        tableView.frame = view.bounds
    }
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { doSearch() }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }

    @objc private func doSearch() {
        results = CMSProvider.shared.search(searchBar.text ?? "")
        emptyLabel.isHidden = !results.isEmpty
        emptyLabel.text = (searchBar.text ?? "").isEmpty
            ? "输入关键词搜索动漫\n支持名称、简介、标签与分类" : "没有找到匹配的动漫"
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { results.count }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let c = tableView.dequeueReusableCell(withIdentifier: BasicCell.reuse, for: indexPath)
        let a = results[indexPath.row]
        c.textLabel?.text = a.title
        c.detailTextLabel?.text = "\(a.area) · \(a.categories.joined(separator: "/"))  |  " + a.summary
        return c
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        searchBar.resignFirstResponder()
        navigationController?.pushViewController(DetailViewController(anime: results[indexPath.row]), animated: true)
    }
}
