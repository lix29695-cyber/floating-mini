import UIKit

// 分类：日漫/国漫/热血/恋爱/悬疑/冒险… 横向筛选 + 海报网格
final class CategoryViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    private let chipScroll = UIScrollView()
    private let collectionView: UICollectionView
    private var chips: [String] = []
    private var selected = "全部"
    private var results: [Anime] = []

    init() {
        let l = UICollectionViewFlowLayout()
        l.sectionInset = UIEdgeInsets(top: 8, left: 16, bottom: 20, right: 16)
        l.minimumLineSpacing = 12; l.minimumInteritemSpacing = 10
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: l)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        chipScroll.showsHorizontalScrollIndicator = false
        view.addSubview(chipScroll)
        collectionView.frame = .zero
        collectionView.dataSource = self; collectionView.delegate = self
        collectionView.register(PosterCell.self, forCellWithReuseIdentifier: PosterCell.reuse)
        view.addSubview(collectionView)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .axDataChanged, object: nil)
        reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let top = view.safeAreaInsets.top
        chipScroll.frame = CGRect(x: 0, y: top, width: view.bounds.width, height: 54)
        collectionView.frame = CGRect(x: 0, y: top + 54, width: view.bounds.width,
                                      height: view.bounds.height - top - 54)
        layoutChips()
    }

    @objc private func reload() {
        chips = ["全部"] + CMSProvider.shared.categories().map { $0.name }
        results = selected == "全部" ? CMSProvider.shared.allAnimes()
                                     : CMSProvider.shared.byCategory(selected)
        layoutChips()
        collectionView.reloadData()
    }
    private func layoutChips() {
        chipScroll.subviews.forEach { $0.removeFromSuperview() }
        var x: CGFloat = 16
        let chipFont = UIFont.systemFont(ofSize: 13, weight: .semibold)
        for name in chips {
            let b = UIButton(type: .system)
            b.setTitle(name, for: .normal)
            b.titleLabel?.font = chipFont
            let on = name == selected
            b.setTitleColor(on ? .white : Theme.textSub, for: .normal)
            b.backgroundColor = on ? Theme.accent : Theme.card
            b.layer.cornerRadius = 16
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            let w = max(52, (name as NSString).size(withAttributes: [.font: chipFont]).width + 28)
            b.frame = CGRect(x: x, y: 11, width: w, height: 32)
            b.addTarget(self, action: #selector(chipTapped(_:)), for: .touchUpInside)
            chipScroll.addSubview(b)
            x += w + 8
        }
        chipScroll.contentSize = CGSize(width: x + 8, height: 54)
    }
    @objc private func chipTapped(_ b: UIButton) {
        selected = b.title(for: .normal) ?? "全部"
        reload()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { results.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let c = collectionView.dequeueReusableCell(withReuseIdentifier: PosterCell.reuse, for: indexPath) as! PosterCell
        c.configure(results[indexPath.item]); return c
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = collectionView.bounds.width
        let cols = max(3, Int(w / 130))
        let cw = (w - 32 - CGFloat(cols - 1) * 10) / CGFloat(cols)
        return CGSize(width: cw, height: 168)
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        navigationController?.pushViewController(DetailViewController(anime: results[indexPath.item]), animated: true)
    }
}
