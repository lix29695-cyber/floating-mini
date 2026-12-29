import UIKit

// 详情页：封面、简介、分类、更新时间、剧集列表、收藏/追番、进入播放
final class DetailViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    private var anime: Anime
    private let cv: UICollectionView
    private var currentEpisodeId: String?

    init(anime: Anime) {
        self.anime = anime
        let l = UICollectionViewFlowLayout()
        l.sectionInset = UIEdgeInsets(top: 8, left: 16, bottom: 24, right: 16)
        l.minimumLineSpacing = 10; l.minimumInteritemSpacing = 8
        cv = UICollectionView(frame: .zero, collectionViewLayout: l)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        cv.frame = view.bounds
        cv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cv.dataSource = self; cv.delegate = self
        cv.register(DetailHeaderCell.self, forCellWithReuseIdentifier: DetailHeaderCell.reuse)
        cv.register(EpisodeCell.self, forCellWithReuseIdentifier: EpisodeCell.reuse)
        cv.register(SectionHeaderView.self,
                    forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                    withReuseIdentifier: SectionHeaderView.reuse)
        view.addSubview(cv)
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .play,
                                                            target: self, action: #selector(playFirst))
    }
    @objc private func playFirst() {
        guard let e = anime.episodes.first else {
            ax_alert("无法播放", "该番剧暂无剧集，请在后台管理中添加"); return
        }
        open(e)
    }
    private func open(_ e: AXEpisode) {
        currentEpisodeId = e.id
        let vc = PlayerViewController(anime: anime, episode: e)
        present(vc, animated: true)
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { 2 }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        section == 0 ? 1 : anime.episodes.count
    }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if indexPath.section == 0 {
            let c = collectionView.dequeueReusableCell(withReuseIdentifier: DetailHeaderCell.reuse, for: indexPath) as! DetailHeaderCell
            c.configure(anime)
            c.onFavorite = { [weak self] in
                guard let self = self else { return }
                UserStore.shared.toggleFavorite(self.anime.id)
                collectionView.reloadItems(at: [IndexPath(item: 0, section: 0)])
            }
            c.onFollow = { [weak self] in
                guard let self = self else { return }
                UserStore.shared.toggleFollowed(self.anime.id)
                collectionView.reloadItems(at: [IndexPath(item: 0, section: 0)])
            }
            return c
        }
        let c = collectionView.dequeueReusableCell(withReuseIdentifier: EpisodeCell.reuse, for: indexPath) as! EpisodeCell
        let e = anime.episodes[indexPath.item]
        c.configure(index: e.index, current: e.id == currentEpisodeId)
        return c
    }
    func collectionView(_ collectionView: UICollectionView,
                        viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let h = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                    withReuseIdentifier: SectionHeaderView.reuse, for: indexPath) as! SectionHeaderView
        h.configure(title: "选集", sub: "共 \(anime.episodes.count) 集")
        return h
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        referenceSizeForHeaderInSection section: Int) -> CGSize {
        section == 1 ? CGSize(width: collectionView.bounds.width, height: 40) : .zero
    }
    func collectionView(_ collectionView: UICollectionView, layout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let w = collectionView.bounds.width
        if indexPath.section == 0 { return CGSize(width: w - 32, height: 412) }
        let cols = max(5, Int(w / 70))
        let cw = (w - 32 - CGFloat(cols - 1) * 8) / CGFloat(cols)
        return CGSize(width: cw, height: 44)
    }
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.section == 1 else { return }
        open(anime.episodes[indexPath.item])
        collectionView.reloadItems(at: [indexPath])
    }
}
