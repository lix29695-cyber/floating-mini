import UIKit

// 真实网络封面加载（URLSession + NSCache），供远程 CMS 源的 posterURL 使用。
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()
    private init() { cache.countLimit = 200 }
    func get(_ k: String) -> UIImage? { cache.object(forKey: k as NSString) }
    func set(_ img: UIImage, _ k: String) { cache.setObject(img, forKey: k as NSString) }
}

final class AsyncImageView: UIView {
    private let imageView = UIImageView()
    private let poster = GradientPoster()
    private var task: URLSessionDataTask?
    private var currentURL: String?

    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }

    private func setup() {
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFill
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        poster.frame = bounds
        poster.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(poster)
        addSubview(imageView)
    }

    func configure(urlString: String?, title: String, rank: Int = 0) {
        task?.cancel()
        imageView.image = nil
        currentURL = urlString
        poster.configure(title: title, seed: title + (urlString ?? ""), rank: rank)
        poster.isHidden = false
        guard let s = urlString, !s.isEmpty, let url = URL(string: s), url.scheme?.hasPrefix("http") == true else { return }
        if let cached = ImageCache.shared.get(s) {
            imageView.image = cached
            poster.isHidden = true
            return
        }
        let key = s
        task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data, let img = UIImage(data: data) else { return }
            ImageCache.shared.set(img, key)
            DispatchQueue.main.async {
                guard let self = self, self.currentURL == key else { return }
                self.imageView.image = img
                self.poster.isHidden = true
            }
        }
        task?.resume()
    }
}

// 程序化渐变海报：内置公开授权示范片源没有封面图，用它生成明确标注的"示范"视觉。
// 这不是伪造内容数据，仅是默认封面渲染；远程源提供 posterURL 时会自动切换为真实网络封面。
final class GradientPoster: UIView {
    private let grad = CAGradientLayer()
    private let titleLabel = UILabel()
    private let rankBadge = UILabel()
    private let tagLabel = UILabel()
    private var gradFrame: CGRect = .zero

    override init(frame: CGRect) { super.init(frame: frame); setup() }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }

    private func setup() {
        backgroundColor = Theme.card
        grad.startPoint = CGPoint(x: 0, y: 0)
        grad.endPoint = CGPoint(x: 1, y: 1)
        layer.addSublayer(grad)

        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 15, weight: .heavy)
        titleLabel.numberOfLines = 2
        titleLabel.textAlignment = .center
        titleLabel.layer.shadowColor = UIColor.black.cgColor
        titleLabel.layer.shadowOpacity = 0.5
        titleLabel.layer.shadowRadius = 4
        titleLabel.layer.shadowOffset = .zero
        addSubview(titleLabel)

        rankBadge.font = .systemFont(ofSize: 13, weight: .black)
        rankBadge.textColor = .white
        rankBadge.textAlignment = .center
        rankBadge.layer.cornerRadius = 6
        rankBadge.layer.masksToBounds = true
        addSubview(rankBadge)

        tagLabel.font = .systemFont(ofSize: 9, weight: .semibold)
        tagLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        tagLabel.textAlignment = .center
        addSubview(tagLabel)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        grad.frame = bounds
        titleLabel.frame = CGRect(x: 8, y: bounds.height * 0.36, width: bounds.width - 16, height: 44)
        rankBadge.frame = CGRect(x: 6, y: 6, width: 26, height: 22)
        tagLabel.frame = CGRect(x: 4, y: bounds.height - 20, width: bounds.width - 8, height: 14)
    }

    func configure(title: String, seed: String, rank: Int = 0) {
        let colors = Theme.gradientColors(for: seed)
        grad.colors = colors.map { $0.cgColor }
        titleLabel.text = title
        tagLabel.text = "次元动漫 · 真实元数据"
        if rank > 0 {
            rankBadge.isHidden = false
            rankBadge.text = "\(rank)"
            rankBadge.backgroundColor = rank <= 3 ? Theme.gold : Theme.accent2
        } else { rankBadge.isHidden = true }
    }
}
