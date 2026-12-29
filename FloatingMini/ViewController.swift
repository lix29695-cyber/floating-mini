import UIKit
import AVKit
import AVFoundation

class ViewController: UIViewController, AVPictureInPictureControllerDelegate, UITextFieldDelegate {

    // 内置频道：全部为公共领域 / Creative Commons 授权影片，或官方公开测试流（合法免费）。
    // 已在当前网络实测可直连（HTTP 200/206，HLS m3u8）。不包含任何盗版采集 / VIP 解析源。
    private let sources: [(name: String, url: String)] = [
        ("Big Buck Bunny · 开放动画电影（CC 授权）",
         "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8"),
        ("Tears of Steel · 开放科幻短片（CC 授权）",
         "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"),
        ("Apple 官方 HLS 多码率测试流",
         "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"),
        ("Mux 公开测试频道",
         "https://test-streams.mux.dev/test_001/stream.m3u8"),
        ("Mux 演示直播流",
         "https://stream.mux.com/v69RSHhFelSm4701snP22dYz2jICy4E4FUyk02rW4gxRM.m3u8"),
        ("Akamai 公开测试直播",
         "https://cph-p2p-msl.akamaized.net/hls/live/2000341/test/master.m3u8")
    ]

    private var player: AVPlayer?
    private let playerLayer = AVPlayerLayer()
    private var pipController: AVPictureInPictureController?
    private var statusObservation: NSKeyValueObservation?
    private var bgGradient: CAGradientLayer?
    private var currentName = ""

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let videoContainer = UIView()
    private let statusLabel = UILabel()
    private let pipButton = UIButton(type: .system)
    private let playPauseButton = UIButton(type: .system)
    private let urlTextField = UITextField()
    private let urlPlayButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupPlayer()
        setupPiP()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        bgGradient?.frame = view.bounds
        playerLayer.frame = videoContainer.bounds
    }

    deinit {
        statusObservation?.invalidate()
    }

    // MARK: - UI
    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1)

        let bg = CAGradientLayer()
        bg.colors = [
            UIColor(red: 0.09, green: 0.11, blue: 0.17, alpha: 1).cgColor,
            UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1).cgColor
        ]
        bg.frame = view.bounds
        view.layer.insertSublayer(bg, at: 0)
        bgGradient = bg

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = true
        view.addSubview(scrollView)
        scrollView.addSubview(stack)

        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill

        let title = UILabel()
        title.text = "影视小窗"
        title.font = .systemFont(ofSize: 30, weight: .bold)
        title.textColor = .white

        let desc = UILabel()
        desc.text = "选一个公开频道，或粘贴你自己的 mp4 / m3u8 地址播放。\n开始播放后切到微信、回桌面，小窗会浮在全局（画中画）。"
        desc.font = .systemFont(ofSize: 14, weight: .regular)
        desc.textColor = UIColor(white: 0.70, alpha: 1)
        desc.numberOfLines = 0

        videoContainer.backgroundColor = .black
        videoContainer.layer.cornerRadius = 12
        videoContainer.clipsToBounds = true
        videoContainer.heightAnchor.constraint(equalToConstant: 210).isActive = true

        statusLabel.text = "请选择下方频道，或输入自己的视频地址"
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.textColor = UIColor(white: 0.65, alpha: 1)
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        styleFilled(pipButton, title: "开启系统小窗",
                    bg: UIColor(red: 0.15, green: 0.55, blue: 0.95, alpha: 1))
        pipButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        pipButton.heightAnchor.constraint(equalToConstant: 52).isActive = true
        pipButton.addTarget(self, action: #selector(pipTapped), for: .touchUpInside)

        styleFilled(playPauseButton, title: "暂停 / 播放",
                    bg: UIColor(white: 0.16, alpha: 1))
        playPauseButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        playPauseButton.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)

        urlTextField.backgroundColor = UIColor(white: 1, alpha: 0.08)
        urlTextField.layer.cornerRadius = 10
        urlTextField.textColor = .white
        urlTextField.tintColor = .white
        urlTextField.font = .systemFont(ofSize: 14)
        urlTextField.keyboardType = .URL
        urlTextField.autocapitalizationType = .none
        urlTextField.autocorrectionType = .no
        urlTextField.returnKeyType = .go
        urlTextField.delegate = self
        urlTextField.attributedPlaceholder = NSAttributedString(
            string: "粘贴视频地址 https://…/x.m3u8 或 .mp4",
            attributes: [.foregroundColor: UIColor(white: 0.45, alpha: 1)]
        )
        let pad = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        urlTextField.leftView = pad
        urlTextField.leftViewMode = .always
        urlTextField.heightAnchor.constraint(equalToConstant: 46).isActive = true

        styleFilled(urlPlayButton, title: "播放该地址",
                    bg: UIColor(red: 0.15, green: 0.55, blue: 0.95, alpha: 1))
        urlPlayButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        urlPlayButton.addTarget(self, action: #selector(urlPlayTapped), for: .touchUpInside)

        let channelTitle = UILabel()
        channelTitle.text = "公开频道（合法免费）"
        channelTitle.font = .systemFont(ofSize: 15, weight: .semibold)
        channelTitle.textColor = UIColor(white: 0.85, alpha: 1)

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(desc)
        stack.addArrangedSubview(videoContainer)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(pipButton)
        stack.addArrangedSubview(playPauseButton)
        stack.addArrangedSubview(urlTextField)
        stack.addArrangedSubview(urlPlayButton)
        stack.addArrangedSubview(channelTitle)

        for (i, s) in sources.enumerated() {
            let b = UIButton(type: .system)
            b.tag = i
            b.setTitle(s.name, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
            b.setTitleColor(.white, for: .normal)
            b.contentHorizontalAlignment = .left
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
            b.backgroundColor = UIColor(white: 1, alpha: 0.08)
            b.layer.cornerRadius = 10
            b.heightAnchor.constraint(equalToConstant: 46).isActive = true
            b.addTarget(self, action: #selector(sourceTapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(b)
        }

        let legal = UILabel()
        legal.text = "内置均为公共领域 / Creative Commons 授权影片，以及 Apple、Mux、Unified Streaming、Akamai 的公开测试流。海外源在国内网络可能加载慢或失败；你也可以粘贴自己有权观看的 mp4 / m3u8 地址（自有服务器、家庭 NAS、已授权直播等）。本 App 不提供、也不聚合任何盗版影视源或 VIP 解析。"
        legal.font = .systemFont(ofSize: 11, weight: .regular)
        legal.textColor = UIColor(white: 0.42, alpha: 1)
        legal.numberOfLines = 0
        stack.addArrangedSubview(legal)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -28),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40)
        ])
    }

    private func styleFilled(_ b: UIButton, title: String, bg: UIColor) {
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        b.backgroundColor = bg
        b.setTitleColor(.white, for: .normal)
        b.tintColor = .white
        b.layer.cornerRadius = 12
    }

    // MARK: - Player
    private func setupPlayer() {
        playerLayer.videoGravity = .resizeAspect
        playerLayer.frame = videoContainer.bounds
        videoContainer.layer.addSublayer(playerLayer)
    }

    private func setupPiP() {
        // 影视播放用 .playback / .moviePlayback，配合后台 audio 模式，保证切到微信/桌面后画中画与声音继续。
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)

        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            statusLabel.text = "此设备不支持画中画"
            pipButton.isEnabled = false
            return
        }

        let pip = AVPictureInPictureController(playerLayer: playerLayer)
        pip?.delegate = self
        // 内联播放时退到后台 / 切到其他 App，系统自动拉起画中画。
        pip?.canStartPictureInPictureAutomaticallyFromInline = true
        pipController = pip
    }

    private func observePlayer(_ p: AVPlayer) {
        statusObservation = p.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch player.timeControlStatus {
                case .playing:
                    self.statusLabel.text = "正在播放：\(self.currentName)\n可点「开启系统小窗」，或直接回桌面 / 切微信自动浮起"
                case .waitingToPlayAtSpecifiedRate:
                    self.statusLabel.text = "缓冲中，请稍候…"
                case .paused:
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    private func loadSource(name: String, urlString: String) {
        guard let url = URL(string: urlString) else {
            statusLabel.text = "地址无效：\(urlString)"
            return
        }
        currentName = name
        let item = AVPlayerItem(url: url)
        if let p = player {
            p.replaceCurrentItem(with: item)
        } else {
            let p = AVPlayer(playerItem: item)
            player = p
            playerLayer.player = p
            observePlayer(p)
        }
        player?.play()
        statusLabel.text = "正在加载：\(name)"
    }

    // MARK: - Actions
    @objc private func sourceTapped(_ sender: UIButton) {
        urlTextField.resignFirstResponder()
        let i = sender.tag
        guard sources.indices.contains(i) else { return }
        let s = sources[i]
        loadSource(name: s.name, urlString: s.url)
    }

    @objc private func urlPlayTapped() {
        let t = urlTextField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        urlTextField.resignFirstResponder()
        guard !t.isEmpty else {
            statusLabel.text = "请先粘贴 mp4 或 m3u8 地址"
            return
        }
        loadSource(name: "自定义地址", urlString: t)
    }

    @objc private func playPauseTapped() {
        guard let p = player else {
            statusLabel.text = "请先选择频道或输入地址"
            return
        }
        if p.rate == 0 {
            p.play()
        } else {
            p.pause()
        }
    }

    @objc private func pipTapped() {
        guard let pip = pipController else {
            statusLabel.text = "此设备不支持画中画"
            return
        }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
            return
        }
        // 画中画要求视频正在播放、playerLayer 已就绪。
        player?.play()
        if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
        } else {
            statusLabel.text = "视频还没准备好：请等画面出现并开始播放后，再点一次「开启系统小窗」；也可以直接回桌面，小窗会自动浮起。"
        }
    }

    // MARK: - UITextFieldDelegate
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        urlPlayTapped()
        return true
    }

    // MARK: - AVPictureInPictureControllerDelegate
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        pipButton.setTitle("关闭系统小窗", for: .normal)
        statusLabel.text = "● 系统小窗已浮起，可切到微信 / 桌面 / 其他 App"
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        pipButton.setTitle("开启系统小窗", for: .normal)
        statusLabel.text = "小窗已关闭，回到 App 内继续播放"
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        pipButton.setTitle("开启系统小窗", for: .normal)
        statusLabel.text = "小窗启动失败：\(error.localizedDescription)。请确认视频已在播放、画面已出现后再试。"
    }
}
