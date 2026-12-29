import UIKit

// 海报卡片（首页瀑布流 / 分类 / 搜索 / 排行榜 / 个人中心通用）
final class PosterCell: UICollectionViewCell {
    static let reuse = "PosterCell"
    private let cover = AsyncImageView()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let scoreLabel = UILabel()

    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }

    private func setup() {
        cover.layer.cornerRadius = 12
        contentView.addSubview(cover)
        titleLabel.textColor = Theme.text
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(titleLabel)
        subLabel.textColor = Theme.textDim
        subLabel.font = .systemFont(ofSize: 10, weight: .regular)
        subLabel.lineBreakMode = .byTruncatingTail
        contentView.addSubview(subLabel)
        scoreLabel.textColor = Theme.gold
        scoreLabel.font = .systemFont(ofSize: 10, weight: .bold)
        scoreLabel.textAlignment = .right
        contentView.addSubview(scoreLabel)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let coverH = contentView.bounds.height - 42
        cover.frame = CGRect(x: 0, y: 0, width: w, height: coverH)
        titleLabel.frame = CGRect(x: 2, y: coverH + 3, width: w - 40, height: 18)
        scoreLabel.frame = CGRect(x: w - 38, y: coverH + 3, width: 36, height: 18)
        subLabel.frame = CGRect(x: 2, y: coverH + 21, width: w - 4, height: 15)
    }
    func configure(_ a: Anime, rank: Int = 0) {
        cover.configure(urlString: a.coverURL, title: a.title, rank: rank)
        titleLabel.text = a.title
        subLabel.text = (a.categories.first ?? a.area) + " · " + a.status
        scoreLabel.text = String(format: "%.1f", a.score)
    }
}

// 分区标题
final class SectionHeaderView: UICollectionReusableView {
    static let reuse = "SectionHeader"
    private let bar = UIView()
    private let label = UILabel()
    private let sub = UILabel()
    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }
    private func setup() {
        bar.backgroundColor = Theme.accent
        bar.layer.cornerRadius = 2
        addSubview(bar)
        label.textColor = Theme.text
        label.font = .systemFont(ofSize: 17, weight: .bold)
        addSubview(label)
        sub.textColor = Theme.textDim
        sub.font = .systemFont(ofSize: 11)
        sub.textAlignment = .right
        addSubview(sub)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        bar.frame = CGRect(x: 16, y: 10, width: 4, height: 20)
        label.frame = CGRect(x: 28, y: 8, width: bounds.width - 140, height: 24)
        sub.frame = CGRect(x: bounds.width - 116, y: 10, width: 100, height: 20)
    }
    func configure(title: String, sub: String = "") { label.text = title; self.sub.text = sub }
}

// 剧集方块
final class EpisodeCell: UICollectionViewCell {
    static let reuse = "EpisodeCell"
    private let label = UILabel()
    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }
    private func setup() {
        contentView.backgroundColor = Theme.card
        contentView.layer.cornerRadius = 10
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = Theme.separator.cgColor
        label.textColor = Theme.text
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        contentView.addSubview(label)
    }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds.insetBy(dx: 4, dy: 4) }
    func configure(index: Int, current: Bool) {
        label.text = "\(index)"
        contentView.backgroundColor = current ? Theme.accent : Theme.card
        label.textColor = current ? .white : Theme.text
    }
}

// 详情页头部（封面 + 简介 + 分类 + 更新时间 + 收藏/追番）
final class DetailHeaderCell: UICollectionViewCell {
    static let reuse = "DetailHeaderCell"
    private let cover = AsyncImageView()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let scoreLabel = UILabel()
    private let metaLabel = UILabel()
    private let summaryLabel = UILabel()
    private let favBtn = UIButton(type: .system)
    private let followBtn = UIButton(type: .system)
    var onFavorite: (() -> Void)?
    var onFollow: (() -> Void)?

    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }

    private func setup() {
        cover.layer.cornerRadius = 14
        contentView.addSubview(cover)
        titleLabel.textColor = Theme.text; titleLabel.font = .systemFont(ofSize: 22, weight: .heavy)
        contentView.addSubview(titleLabel)
        subLabel.textColor = Theme.textSub; subLabel.font = .systemFont(ofSize: 13)
        contentView.addSubview(subLabel)
        scoreLabel.textColor = Theme.gold; scoreLabel.font = .systemFont(ofSize: 15, weight: .bold)
        scoreLabel.textAlignment = .right
        contentView.addSubview(scoreLabel)
        metaLabel.textColor = Theme.cyan; metaLabel.font = .systemFont(ofSize: 12)
        metaLabel.numberOfLines = 2
        contentView.addSubview(metaLabel)
        summaryLabel.textColor = Theme.textSub; summaryLabel.font = .systemFont(ofSize: 13)
        summaryLabel.numberOfLines = 0
        contentView.addSubview(summaryLabel)
        for (b, t) in [(favBtn, "收藏"), (followBtn, "追番")] {
            b.setTitle(t, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
            b.backgroundColor = Theme.cardHi; b.tintColor = Theme.text
            b.layer.cornerRadius = 10
            contentView.addSubview(b)
        }
        favBtn.addTarget(self, action: #selector(fav), for: .touchUpInside)
        followBtn.addTarget(self, action: #selector(follow), for: .touchUpInside)
    }
    @objc private func fav() { onFavorite?() }
    @objc private func follow() { onFollow?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        cover.frame = CGRect(x: 16, y: 8, width: 130, height: 180)
        titleLabel.frame = CGRect(x: 158, y: 12, width: w - 158 - 16, height: 28)
        scoreLabel.frame = CGRect(x: w - 66, y: 12, width: 50, height: 24)
        subLabel.frame = CGRect(x: 158, y: 44, width: w - 158 - 16, height: 20)
        metaLabel.frame = CGRect(x: 158, y: 70, width: w - 158 - 16, height: 50)
        summaryLabel.frame = CGRect(x: 16, y: 198, width: w - 32, height: 150)
        let bw = (w - 40) / 2
        favBtn.frame = CGRect(x: 16, y: 356, width: bw, height: 42)
        followBtn.frame = CGRect(x: 24 + bw, y: 356, width: bw, height: 42)
    }

    func configure(_ a: Anime) {
        cover.configure(urlString: a.coverURL, title: a.title)
        titleLabel.text = a.title
        subLabel.text = a.subtitle.isEmpty ? a.area : a.subtitle
        scoreLabel.text = String(format: "★ %.1f", a.score)
        metaLabel.text = "\(a.year) · \(a.status) · 更新 \(a.updatedAt)\n" + a.categories.joined(separator: " / ")
        summaryLabel.text = a.summary
        favBtn.setTitle(UserStore.shared.isFavorite(a.id) ? "★ 已收藏" : "☆ 收藏", for: .normal)
        followBtn.setTitle(UserStore.shared.isFollowed(a.id) ? "✓ 已追番" : "+ 追番", for: .normal)
    }
}

// 通用表格行
final class BasicCell: UITableViewCell {
    static let reuse = "BasicCell"
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.card
        contentView.backgroundColor = Theme.card
        textLabel?.textColor = Theme.text
        textLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        detailTextLabel?.textColor = Theme.textDim
        detailTextLabel?.font = .systemFont(ofSize: 12)
        detailTextLabel?.numberOfLines = 2
        accessoryType = .disclosureIndicator
        selectionStyle = .default
        let v = UIView(); v.backgroundColor = Theme.cardHi; selectedBackgroundView = v
    }
    required init?(coder: NSCoder) { fatalError() }
}
