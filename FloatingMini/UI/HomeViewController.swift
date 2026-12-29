import UIKit

// 首页：热门推荐 / 最新更新 / 排行榜 / 全部海报瀑布流
final class HomeViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    private let collectionView: UICollectionView
    private let titles = ["热门推荐", "最新更新", "排行榜", "全部番剧"]
    private var data: [[Anime]] = []

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 8, left: 16, bottom: 20, right: 16)
        layout.minimumLineSpacing = 12
        layout.minimumInteritemSpacing = 10
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        collectionView.frame = view.bounds
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.reuse)
        collectionView.register(SectionHeaderView.self,
                                forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                withReuseIdentifier: SectionHeaderView.reuse)
        view.addSubview(collectionView)

        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .refresh,
                                                            target: self, action: #selector(refresh))
        let label = UILabel()
        label.text = "次元动漫  ·  公开授权示范库"
        label.textColor = Theme.text
        label.font = .systemFont(ofSize: 17, weight: .heavy)
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: label)

        NotificationCenter.default.addObserver(self, selector: #selector(reload),
                                               name: .axDataChanged, object: nil)
        reload()
    }

    @objc private func reload() {
        let p = CMSProvider.shared
        data = [Array(p.hot().prefix(6)), Array(p.latest().prefix(6)),
                Array(p.ranked().prefix(6)), p.allAnimes()]
        collectionView.reloadData()
    }

    @objc private func refresh() {
        let a = UIAlertController(title: "批量更新", message: "从所有已启用内容源重新拉取最新数据（真实网络请求）", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "开始更新", style: .default) { [weak self] _ in
            CMSProvider.shared.refresh { n, logs in
                self?.ax_alert("更新完成", "成功 \(n) 个源\n" + logs.joined(separator: "\n"))
                self?.reload()
            }
        })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(a, animated: true)
    }

    // MARK: - DataSource
    func numberOfSections(in collectionView: UICollectionView) -> Int { data.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        data[section].count
    }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: PosterCell.reuse, for: indexPath) as! PosterCell
        let a = data[indexPath.section][indexPath.item]
        cell.configure(a, rank: indexPath.section == 2 ? indexPath.item + 1 : 0)
        return cell
    }
    func collectionView(_ collectionView: UICollectionView,
                        viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let h = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                        withReuseIdentifier: SectionHeaderView.reuse, for: indexPath) as! SectionHeaderView
        h.configure(title: titles[indexPath.section], sub: "\(data[indexPath.section].count) 部")
        return h
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        referenceSizeForHeaderInSection section: Int) -> CGSize {
        CGSize(width: collectionView.bounds.width, height: 40)
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = collectionView.bounds.width
        if indexPath.section == 0 {
            let cw = (w - 32 - 10) / 2
            return CGSize(width: cw, height: 210)
        }
        let cols = max(3, Int(w / 130))
        let cw = (w - 32 - CGFloat(cols - 1) * 10) / CGFloat(cols)
        return CGSize(width: cw, height: 168)
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let a = data[indexPath.section][indexPath.item]
        navigationController?.pushViewController(DetailViewController(anime: a), animated: true)
    }
}
