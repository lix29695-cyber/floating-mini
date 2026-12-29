import UIKit
import AVKit
import AVFoundation

class ViewController: UIViewController, AVPictureInPictureControllerDelegate {

    private var pipController: AVPictureInPictureController?
    private var pipContentVC: PipContentViewController?
    private let statusLabel = UILabel()
    private let startButton = UIButton(type: .system)
    private let sourceView = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        UIDevice.current.isBatteryMonitoringEnabled = true
        setupUI()
        setupPiP()
    }

    // MARK: - UI
    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1)
        let grad = CAGradientLayer()
        grad.colors = [
            UIColor(red: 0.09, green: 0.11, blue: 0.17, alpha: 1).cgColor,
            UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1).cgColor
        ]
        grad.frame = view.bounds
        view.layer.insertSublayer(grad, at: 0)

        let title = UILabel()
        title.text = "系统小窗"
        title.font = .systemFont(ofSize: 32, weight: .bold)
        title.textColor = .white
        title.textAlignment = .center

        let desc = UILabel()
        desc.text = "开启后按 Home 回桌面、或切到微信，\n小窗会一直浮在所有 App 上方（画中画）"
        desc.font = .systemFont(ofSize: 14, weight: .regular)
        desc.textColor = UIColor(white: 0.68, alpha: 1)
        desc.textAlignment = .center
        desc.numberOfLines = 0

        startButton.setTitle("开启系统小窗", for: .normal)
        startButton.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        startButton.backgroundColor = UIColor(red: 0.15, green: 0.55, blue: 0.95, alpha: 1)
        startButton.tintColor = .white
        startButton.layer.cornerRadius = 14
        startButton.heightAnchor.constraint(equalToConstant: 54).isActive = true
        startButton.addTarget(self, action: #selector(togglePip), for: .touchUpInside)

        statusLabel.text = "准备中…"
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.textColor = UIColor(white: 0.62, alpha: 1)
        statusLabel.textAlignment = .center

        let tip = UILabel()
        tip.text = "小窗内点击切换 大屏 / 灵动岛\n拖动与缩放用系统画中画手势"
        tip.font = .systemFont(ofSize: 12, weight: .regular)
        tip.textColor = UIColor(white: 0.45, alpha: 1)
        tip.textAlignment = .center
        tip.numberOfLines = 0

        let stack = UIStackView(arrangedSubviews: [title, desc, startButton, statusLabel, tip])
        stack.axis = .vertical
        stack.spacing = 18
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 36),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -36)
        ])

        sourceView.frame = CGRect(x: view.bounds.midX - 1, y: view.bounds.midY - 1, width: 2, height: 2)
        view.addSubview(sourceView)
    }

    // MARK: - PiP
    private func setupPiP() {
        // 激活音频会话，保证画中画在后台稳定运行
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            statusLabel.text = "此设备不支持画中画"
            startButton.isEnabled = false
            return
        }
        let contentVC = PipContentViewController()
        contentVC.preferredContentSize = CGSize(width: 210, height: 250)
        pipContentVC = contentVC
        let source = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: sourceView,
            contentViewController: contentVC
        )
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        pipController = controller
        updateStatus()
    }

    private func updateStatus() {
        guard let c = pipController else { return }
        if c.isPictureInPictureActive {
            statusLabel.text = "● 系统小窗已浮起 · 可切到微信 / 桌面"
            startButton.setTitle("关闭系统小窗", for: .normal)
        } else {
            statusLabel.text = "点击上方按钮开启"
            startButton.setTitle("开启系统小窗", for: .normal)
        }
    }

    @objc private func togglePip() {
        guard let c = pipController else { return }
        if c.isPictureInPictureActive {
            c.stopPictureInPicture()
        } else {
            c.startPictureInPicture()
        }
    }

    // MARK: - AVPictureInPictureControllerDelegate
    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        updateStatus()
    }
    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        updateStatus()
    }
    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        statusLabel.text = "启动失败：\(error.localizedDescription)"
    }
}

// MARK: - PipContentViewController (画中画里显示的自定义小窗)
class PipContentViewController: AVPictureInPictureVideoCallViewController {

    private var compact = false
    private var timer: Timer?
    private let container = UIView()
    private let timeLabel = UILabel()
    private let dateLabel = UILabel()
    private let batteryLabel = UILabel()
    private let island = UIView()
    private let badge = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        container.backgroundColor = UIColor(white: 0.08, alpha: 0.94)
        container.layer.cornerRadius = 24
        container.layer.borderWidth = 1.5
        container.layer.borderColor = UIColor(white: 1, alpha: 0.18).cgColor
        view.addSubview(container)

        island.backgroundColor = .black
        island.layer.cornerRadius = 10
        badge.text = "●"
        badge.textColor = UIColor(red: 0.3, green: 0.9, blue: 0.5, alpha: 1)
        badge.font = .systemFont(ofSize: 10)

        timeLabel.textColor = .white
        timeLabel.textAlignment = .center
        dateLabel.font = .systemFont(ofSize: 13, weight: .medium)
        dateLabel.textColor = UIColor(white: 0.72, alpha: 1)
        dateLabel.textAlignment = .center
        batteryLabel.textColor = UIColor(red: 0.35, green: 0.9, blue: 0.55, alpha: 1)
        batteryLabel.textAlignment = .center

        for v in [island, badge, timeLabel, dateLabel, batteryLabel] {
            container.addSubview(v)
        }

        let tap = UITapGestureRecognizer(target: self, action: #selector(onTap))
        container.addGestureRecognizer(tap)

        layoutContent()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    private func layoutContent() {
        let w: CGFloat = compact ? 200 : 210
        let h: CGFloat = compact ? 56 : 250
        preferredContentSize = CGSize(width: w, height: h)
        container.frame = CGRect(x: 0, y: 0, width: w, height: h)
        island.isHidden = !compact
        badge.isHidden = compact
        if compact {
            island.frame = CGRect(x: (w - 56) / 2, y: 8, width: 56, height: 16)
            badge.frame = CGRect(x: 10, y: 19, width: 14, height: 14)
            timeLabel.frame = CGRect(x: 24, y: 6, width: 110, height: 44)
            timeLabel.font = .monospacedDigitSystemFont(ofSize: 24, weight: .semibold)
            timeLabel.textAlignment = .left
            batteryLabel.frame = CGRect(x: 134, y: 17, width: 60, height: 22)
            batteryLabel.font = .systemFont(ofSize: 11, weight: .semibold)
            dateLabel.isHidden = true
        } else {
            island.frame = CGRect(x: (w - 64) / 2, y: 10, width: 64, height: 18)
            timeLabel.frame = CGRect(x: 0, y: 42, width: w, height: 62)
            timeLabel.font = .monospacedDigitSystemFont(ofSize: 46, weight: .semibold)
            timeLabel.textAlignment = .center
            dateLabel.frame = CGRect(x: 0, y: 106, width: w, height: 22)
            batteryLabel.frame = CGRect(x: 0, y: 140, width: w, height: 24)
            batteryLabel.font = .systemFont(ofSize: 13, weight: .semibold)
            dateLabel.isHidden = false
        }
    }

    @objc private func onTap() {
        compact.toggle()
        UIView.animate(withDuration: 0.25) { self.layoutContent() }
    }

    private func refresh() {
        let now = Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:ss"
        timeLabel.text = f.string(from: now)
        f.dateFormat = "M月d日 EEEE"
        dateLabel.text = f.string(from: now)
        let level = UIDevice.current.batteryLevel
        batteryLabel.text = level < 0 ? "电量 --" : String(format: "电量 %.0f%%", level * 100)
    }

    deinit { timer?.invalidate() }
}
