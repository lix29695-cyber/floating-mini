import UIKit

class ViewController: UIViewController {

    // MARK: - Properties
    private let floatingPanel = FloatingMiniPanel()
    private var timer: Timer?

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
        UIDevice.current.isBatteryMonitoringEnabled = true
        setupBackground()
        setupControls()
        setupFloatingPanel()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.floatingPanel.refresh()
        }
        floatingPanel.refresh()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 保持悬浮窗在可视范围内
        let p = floatingPanel.center
        let pad: CGFloat = 20
        let minX = pad + floatingPanel.bounds.width / 2
        let maxX = view.bounds.width - pad - floatingPanel.bounds.width / 2
        let minY = pad + floatingPanel.bounds.height / 2 + 40
        let maxY = view.bounds.height - pad - floatingPanel.bounds.height / 2
        floatingPanel.center = CGPoint(
            x: min(max(p.x, minX), maxX),
            y: min(max(p.y, minY), maxY)
        )
    }

    // MARK: - Background
    private func setupBackground() {
        let grad = CAGradientLayer()
        grad.colors = [
            UIColor(red: 0.09, green: 0.11, blue: 0.17, alpha: 1).cgColor,
            UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1).cgColor
        ]
        grad.frame = view.bounds
        grad.locations = [0, 1]
        view.layer.insertSublayer(grad, at: 0)
    }

    // MARK: - Floating Panel
    private func setupFloatingPanel() {
        view.addSubview(floatingPanel)
        floatingPanel.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY - 60)
    }

    // MARK: - Controls
    private func setupControls() {
        let title = UILabel()
        title.text = "悬浮小屏"
        title.font = .systemFont(ofSize: 30, weight: .bold)
        title.textColor = .white
        title.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "拖动上方小窗自由摆放 · 点小窗切换大小"
        subtitle.font = .systemFont(ofSize: 13, weight: .regular)
        subtitle.textColor = UIColor(white: 0.65, alpha: 1)
        subtitle.textAlignment = .center

        let card = UIView()
        card.backgroundColor = UIColor(white: 0.12, alpha: 0.9)
        card.layer.cornerRadius = 18
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor(white: 1, alpha: 0.08).cgColor

        let opacityLabel = UILabel()
        opacityLabel.text = "透明度"
        opacityLabel.textColor = .white
        opacityLabel.font = .systemFont(ofSize: 14, weight: .medium)

        let opacitySlider = UISlider()
        opacitySlider.minimumValue = 0.25
        opacitySlider.maximumValue = 1.0
        opacitySlider.value = 1.0
        opacitySlider.addTarget(self, action: #selector(opacityChanged(_:)), for: .valueChanged)

        let opacityRow = UIStackView(arrangedSubviews: [opacityLabel, opacitySlider])
        opacityRow.axis = .horizontal
        opacityRow.spacing = 12
        opacityRow.alignment = .center

        let sizeBtn = makeButton(title: "切换 大屏 / 小胶囊")
        sizeBtn.addTarget(self, action: #selector(toggleSize), for: .touchUpInside)

        let resetBtn = makeButton(title: "居中复位")
        resetBtn.addTarget(self, action: #selector(resetPosition), for: .touchUpInside)

        let btnRow = UIStackView(arrangedSubviews: [sizeBtn, resetBtn])
        btnRow.axis = .horizontal
        btnRow.spacing = 10
        btnRow.distribution = .fillEqually

        let cardStack = UIStackView(arrangedSubviews: [opacityRow, btnRow])
        cardStack.axis = .vertical
        cardStack.spacing = 16
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16)
        ])

        let stack = UIStackView(arrangedSubviews: [title, subtitle, card])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -30)
        ])
    }

    private func makeButton(title: String) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        btn.backgroundColor = UIColor(red: 0.16, green: 0.20, blue: 0.30, alpha: 1)
        btn.tintColor = .white
        btn.layer.cornerRadius = 12
        btn.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return btn
    }

    // MARK: - Actions
    @objc private func opacityChanged(_ slider: UISlider) {
        floatingPanel.alpha = CGFloat(slider.value)
    }

    @objc private func toggleSize() {
        floatingPanel.toggleCompact()
    }

    @objc private func resetPosition() {
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
            self.floatingPanel.center = CGPoint(x: self.view.bounds.midX, y: self.view.bounds.midY - 60)
            self.floatingPanel.alpha = 1.0
        }
    }
}

// MARK: - FloatingMiniPanel
class FloatingMiniPanel: UIView {

    private var compact = false
    private let expandedSize = CGSize(width: 170, height: 300)
    private let compactSize = CGSize(width: 168, height: 54)

    private let timeLabel = UILabel()
    private let dateLabel = UILabel()
    private let batteryLabel = UILabel()
    private let infoLabel = UILabel()
    private let island = UIView()
    private let badge = UILabel()

    override init(frame: CGRect) {
        super.init(frame: CGRect(origin: .zero, size: CGSize(width: 170, height: 300)))
        commonInit()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        backgroundColor = UIColor(white: 0.10, alpha: 0.96)
        layer.cornerRadius = 28
        layer.borderWidth = 1.5
        layer.borderColor = UIColor(white: 1, alpha: 0.18).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 22
        layer.shadowOffset = CGSize(width: 0, height: 10)
        clipsToBounds = true
        isUserInteractionEnabled = true

        island.backgroundColor = .black
        island.layer.cornerRadius = 10
        addSubview(island)

        badge.text = "●"
        badge.textColor = UIColor(red: 0.3, green: 0.9, blue: 0.5, alpha: 1)
        badge.font = .systemFont(ofSize: 11)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 46, weight: .semibold)
        timeLabel.textColor = .white
        timeLabel.textAlignment = .center

        dateLabel.font = .systemFont(ofSize: 13, weight: .medium)
        dateLabel.textColor = UIColor(white: 0.7, alpha: 1)
        dateLabel.textAlignment = .center

        batteryLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        batteryLabel.textColor = UIColor(red: 0.35, green: 0.9, blue: 0.55, alpha: 1)
        batteryLabel.textAlignment = .center

        infoLabel.font = .systemFont(ofSize: 10, weight: .regular)
        infoLabel.textColor = UIColor(white: 0.5, alpha: 1)
        infoLabel.textAlignment = .center
        infoLabel.numberOfLines = 0

        for v in [timeLabel, dateLabel, batteryLabel, infoLabel, badge] {
            addSubview(v)
        }

        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan.cancelsTouchesInView = false
        addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap))
        addGestureRecognizer(tap)

        layoutContent()
    }

    private func layoutContent() {
        let s = compact ? compactSize : expandedSize
        frame = CGRect(origin: frame.origin, size: s)
        island.isHidden = compact
        badge.isHidden = !compact
        island.frame = CGRect(x: (s.width - 68) / 2, y: 10, width: 68, height: 18)

        if compact {
            badge.frame = CGRect(x: 12, y: 20, width: 16, height: 16)
            timeLabel.frame = CGRect(x: 28, y: 6, width: 92, height: 42)
            timeLabel.font = .monospacedDigitSystemFont(ofSize: 24, weight: .semibold)
            timeLabel.textAlignment = .left
            batteryLabel.frame = CGRect(x: 118, y: 16, width: 42, height: 22)
            batteryLabel.font = .systemFont(ofSize: 11, weight: .semibold)
            dateLabel.isHidden = true
            infoLabel.isHidden = true
        } else {
            badge.isHidden = true
            timeLabel.frame = CGRect(x: 0, y: 46, width: s.width, height: 62)
            timeLabel.font = .monospacedDigitSystemFont(ofSize: 46, weight: .semibold)
            timeLabel.textAlignment = .center
            dateLabel.frame = CGRect(x: 0, y: 108, width: s.width, height: 20)
            batteryLabel.frame = CGRect(x: 0, y: 142, width: s.width, height: 22)
            batteryLabel.font = .systemFont(ofSize: 13, weight: .semibold)
            infoLabel.frame = CGRect(x: 12, y: 182, width: s.width - 24, height: 90)
            dateLabel.isHidden = false
            infoLabel.isHidden = false
        }
    }

    func toggleCompact() {
        compact.toggle()
        UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
            self.layoutContent()
        }
    }

    func refresh() {
        let now = Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:ss"
        timeLabel.text = f.string(from: now)
        f.dateFormat = "M月d日 EEEE"
        dateLabel.text = f.string(from: now)

        let level = UIDevice.current.batteryLevel
        batteryLabel.text = level < 0 ? "电量 --" : String(format: "电量 %.0f%%", level * 100)

        let model = UIDevice.current.model
        let os = UIDevice.current.systemVersion
        infoLabel.text = "\(model)\niOS \(os)\n巨魔悬浮小屏"
    }

    @objc private func onTap() {
        toggleCompact()
    }

    @objc private func onPan(_ g: UIPanGestureRecognizer) {
        guard let sup = superview else { return }
        let t = g.translation(in: sup)
        center = CGPoint(x: center.x + t.x, y: center.y + t.y)
        g.setTranslation(.zero, in: sup)
    }
}
