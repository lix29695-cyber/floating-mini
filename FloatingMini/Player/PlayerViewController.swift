import UIKit
import AVKit
import AVFoundation

// 全屏播放页：整合 AVPlayer 引擎、选集、倍速、进度记忆、备用源切换、错误提示、画中画。
final class PlayerViewController: UIViewController, PlayerEngineDelegate, AVPictureInPictureControllerDelegate {

    private var anime: Anime
    private var episode: AXEpisode
    private let engine = PlayerEngine()
    private let playerLayer = AVPlayerLayer()

    private let topBar = UIView()
    private let bottomBar = UIView()
    private let backBtn = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let lineLabel = UILabel()
    private let statusLabel = UILabel()
    private let loading = UIActivityIndicatorView(style: .large)
    private let playBtn = UIButton(type: .system)
    private let timeLabel = UILabel()
    private let slider = UISlider()
    private let rateBtn = UIButton(type: .system)
    private let episodeBtn = UIButton(type: .system)
    private let lineBtn = UIButton(type: .system)
    private let pipBtn = UIButton(type: .system)
    private var pip: AVPictureInPictureController?

    private var dragging = false
    private var resolvedSources: [PlayURL] = []
    private var lastSave: TimeInterval = 0
    private var controlsHidden = false
    private var hideTimer: Timer?

    init(anime: Anime, episode: AXEpisode) {
        self.anime = anime; self.episode = episode
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var shouldAutorotate: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
        playerLayer.player = engine.player
        view.layer.addSublayer(playerLayer)
        engine.delegate = self
        setupUI()
        setupPiP()
        start()
        autoHideControls()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        playerLayer.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        hideTimer?.invalidate()
        let t = CMTimeGetSeconds(engine.player.currentTime())
        if t.isFinite, t > 0 {
            UserStore.shared.record(anime: anime, episode: episode, seconds: t, duration: engine.duration)
        }
        engine.stop()
    }

    // MARK: - UI
    private func setupUI() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleControls))
        view.addGestureRecognizer(tap)

        topBar.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        bottomBar.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        view.addSubview(topBar); view.addSubview(bottomBar)

        backBtn.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        backBtn.tintColor = .white
        backBtn.addTarget(self, action: #selector(close), for: .touchUpInside)
        topBar.addSubview(backBtn)

        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        topBar.addSubview(titleLabel)

        lineLabel.textColor = Theme.cyan
        lineLabel.font = .systemFont(ofSize: 11, weight: .medium)
        topBar.addSubview(lineLabel)

        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center
        statusLabel.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        statusLabel.layer.cornerRadius = 8
        statusLabel.layer.masksToBounds = true
        view.addSubview(statusLabel)

        loading.color = .white
        view.addSubview(loading)

        playBtn.setImage(UIImage(systemName: "pause.fill"), for: .normal)
        playBtn.tintColor = .white
        playBtn.addTarget(self, action: #selector(playPause), for: .touchUpInside)
        bottomBar.addSubview(playBtn)

        timeLabel.textColor = .white
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        timeLabel.text = "00:00 / 00:00"
        bottomBar.addSubview(timeLabel)

        slider.minimumValue = 0; slider.maximumValue = 1; slider.value = 0
        slider.tintColor = Theme.accent
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderDown), for: .touchDown)
        slider.addTarget(self, action: #selector(sliderUp), for: [.touchUpInside, .touchUpOutside])
        bottomBar.addSubview(slider)

        func mkBtn(_ b: UIButton, _ title: String) {
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
            b.tintColor = .white
            b.backgroundColor = UIColor.white.withAlphaComponent(0.14)
            b.layer.cornerRadius = 8
            b.contentEdgeInsets = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
            bottomBar.addSubview(b)
        }
        mkBtn(rateBtn, "倍速 1.0x"); mkBtn(episodeBtn, "选集"); mkBtn(lineBtn, "线路"); mkBtn(pipBtn, "画中画")
        rateBtn.addTarget(self, action: #selector(chooseRate), for: .touchUpInside)
        episodeBtn.addTarget(self, action: #selector(chooseEpisode), for: .touchUpInside)
        lineBtn.addTarget(self, action: #selector(chooseLine), for: .touchUpInside)
        pipBtn.addTarget(self, action: #selector(togglePiP), for: .touchUpInside)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        topBar.frame = CGRect(x: 0, y: 0, width: w, height: 76)
        backBtn.frame = CGRect(x: 12, y: 30, width: 40, height: 40)
        titleLabel.frame = CGRect(x: 58, y: 30, width: w - 76, height: 22)
        lineLabel.frame = CGRect(x: 58, y: 52, width: w - 76, height: 16)

        let bh: CGFloat = 128
        bottomBar.frame = CGRect(x: 0, y: h - bh - view.safeAreaInsets.bottom, width: w, height: bh + view.safeAreaInsets.bottom)
        playBtn.frame = CGRect(x: 14, y: 10, width: 34, height: 34)
        timeLabel.frame = CGRect(x: 56, y: 14, width: 120, height: 24)
        slider.frame = CGRect(x: 14, y: 50, width: w - 28, height: 24)
        let bw: CGFloat = 74, gap: CGFloat = 8
        var x = gap + 14
        for b in [rateBtn, episodeBtn, lineBtn, pipBtn] {
            b.frame = CGRect(x: x, y: 84, width: bw, height: 32)
            x += bw + gap
        }
        statusLabel.frame = CGRect(x: 24, y: h / 2 - 40, width: w - 48, height: 80)
        loading.center = CGPoint(x: w / 2, y: h / 2)
    }

    // 使用自动布局之外手动摆位，需在旋转后刷新
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); view.setNeedsLayout() }

    private func setupPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { pipBtn.isHidden = true; return }
        pip = AVPictureInPictureController(playerLayer: playerLayer)
        pip?.delegate = self
        pip?.canStartPictureInPictureAutomaticallyFromInline = true
    }

    private func start() {
        titleLabel.text = anime.title + " · " + episode.title
        statusLabel.isHidden = false
        statusLabel.text = "正在解析播放地址…"
        // 由独立播放源模块聚合：用户自定义绑定 + 授权订阅 / 正版平台接口
        PlaySourceManager.shared.resolve(animeId: anime.id, episodeId: episode.id) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let urls):
                self.resolvedSources = urls
                let preferred = UserDefaults.standard.string(forKey: "ax.preferredLine." + self.anime.id)
                let ordered = PlaySourceResolver.ordered(urls, preferredId: preferred)
                let saved = UserStore.shared.savedProgress(animeId: self.anime.id, episodeId: self.episode.id)
                self.statusLabel.text = saved > 1 ? "已记忆进度 \(self.fmt(saved))，正在续播…" : "正在加载…"
                self.engine.play(sources: ordered, startAt: saved)
            case .failure(let e):
                self.resolvedSources = []
                self.showPlaybackError(e)
            }
        }
    }

    /// 明确错误：标题 + 原因 + 可操作建议（要求 7）
    private func showPlaybackError(_ e: PlaybackError) {
        loading.stopAnimating()
        statusLabel.isHidden = false
        statusLabel.text = "【\(e.title)】\n" + (e.errorDescription ?? "播放地址不可用") + "\n\n建议：" + e.recovery
        lineLabel.text = "无可用线路 · 到「我的 → 播放源管理」配置"
        playBtn.setImage(UIImage(systemName: "play.fill"), for: .normal)
    }

    // MARK: - Actions
    @objc private func close() { dismiss(animated: true) }
    @objc private func playPause() { engine.togglePlayPause(); autoHideControls() }
    @objc private func sliderDown() { dragging = true }
    @objc private func sliderUp() {
        dragging = false
        engine.seek(to: Double(slider.value) * max(engine.duration, 0.1))
        autoHideControls()
    }
    @objc private func sliderChanged() {
        timeLabel.text = fmt(Double(slider.value) * engine.duration) + " / " + fmt(engine.duration)
    }
    @objc private func toggleControls() {
        controlsHidden.toggle()
        topBar.isHidden = controlsHidden
        bottomBar.isHidden = controlsHidden
        if !controlsHidden { autoHideControls() }
    }
    private func autoHideControls() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self = self, !self.controlsHidden, self.engine.state == .playing else { return }
            self.controlsHidden = true; self.topBar.isHidden = true; self.bottomBar.isHidden = true
        }
    }

    private func presentSheet(_ sheet: UIAlertController, from v: UIView) {
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = v; pop.sourceRect = v.bounds; pop.permittedArrowDirections = .any
        }
        present(sheet, animated: true)
        autoHideControls()
    }

    @objc private func chooseRate() {
        let s = UIAlertController(title: "播放倍速", message: nil, preferredStyle: .actionSheet)
        for r: Float in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0] {
            s.addAction(UIAlertAction(title: String(format: "%.2gx", r), style: .default) { [weak self] _ in
                self?.engine.setRate(r)
                self?.rateBtn.setTitle(String(format: "倍速 %.2gx", r), for: .normal)
            })
        }
        s.addAction(UIAlertAction(title: "取消", style: .cancel))
        presentSheet(s, from: rateBtn)
    }

    @objc private func chooseEpisode() {
        let s = UIAlertController(title: "选集 · 共 \(anime.episodes.count) 集", message: nil, preferredStyle: .actionSheet)
        for e in anime.episodes {
            let mark = e.id == episode.id ? " ● 正在播放" : ""
            s.addAction(UIAlertAction(title: "第 \(e.index) 集  \(e.title)\(mark)", style: .default) { [weak self] _ in
                guard let self = self else { return }
                self.saveCurrent()
                self.episode = e
                self.engine.setRate(1.0)
                self.rateBtn.setTitle("倍速 1.00x", for: .normal)
                self.start()
            })
        }
        s.addAction(UIAlertAction(title: "取消", style: .cancel))
        presentSheet(s, from: episodeBtn)
    }

    @objc private func chooseLine() {
        let lines = engine.sources.isEmpty ? resolvedSources : engine.sources
        guard !lines.isEmpty else {
            showPlaybackError(.notConfigured); return
        }
        let s = UIAlertController(title: "播放线路（支持失败自动切换）",
                                  message: "共 \(lines.count) 条备用线路 · 来源：独立播放源管理模块",
                                  preferredStyle: .actionSheet)
        for (i, p) in lines.enumerated() {
            let mark = i == engine.currentIndex ? " ●" : ""
            s.addAction(UIAlertAction(title: "\(p.name) · \(p.quality)\(mark)", style: .default) { [weak self] _ in
                guard let self = self else { return }
                UserDefaults.standard.set(p.id, forKey: "ax.preferredLine." + self.anime.id)
                self.engine.switchTo(index: i)
            })
        }
        let detect = UIAlertAction(title: "检测全部线路可达性", style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.statusLabel.isHidden = false
            self.statusLabel.text = "正在检测线路…"
            PlaySourceResolver.shared.detectAll(lines) { results in
                let txt = results.map { "\($0.1 ? "✅" : "❌") \($0.0.name) \($0.3)" }.joined(separator: "\n")
                self.statusLabel.text = txt
            }
        }
        s.addAction(detect)
        s.addAction(UIAlertAction(title: "取消", style: .cancel))
        presentSheet(s, from: lineBtn)
    }

    @objc private func togglePiP() {
        guard let pip = pip else { statusLabel.text = "此设备不支持画中画"; return }
        if pip.isPictureInPictureActive { pip.stopPictureInPicture(); return }
        if pip.isPictureInPicturePossible { pip.startPictureInPicture() }
        else { statusLabel.text = "视频尚未就绪，请等画面出现后再开启画中画" }
    }

    private func saveCurrent() {
        let t = CMTimeGetSeconds(engine.player.currentTime())
        if t.isFinite, t > 0 {
            UserStore.shared.record(anime: anime, episode: episode, seconds: t, duration: engine.duration)
        }
    }

    private func fmt(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "00:00" }
        let t = Int(s)
        return String(format: "%02d:%02d", t / 60, t % 60)
    }

    // MARK: - PlayerEngineDelegate
    func playerEngine(_ engine: PlayerEngine, didUpdateTime time: Double, duration: Double) {
        if !dragging {
            timeLabel.text = fmt(time) + " / " + fmt(duration)
            if duration > 0 { slider.value = Float(time / duration) }
        }
        if Date().timeIntervalSince1970 - lastSave > 5, time > 1 {
            lastSave = Date().timeIntervalSince1970
            UserStore.shared.record(anime: anime, episode: episode, seconds: time, duration: duration)
        }
    }
    func playerEngine(_ engine: PlayerEngine, didChange state: PlayerEngine.State) {
        switch state {
        case .loading: loading.startAnimating(); statusLabel.text = "正在缓冲…"; playBtn.setImage(UIImage(systemName: "pause.fill"), for: .normal)
        case .playing: loading.stopAnimating(); statusLabel.isHidden = true; playBtn.setImage(UIImage(systemName: "pause.fill"), for: .normal); autoHideControls()
        case .paused:  loading.stopAnimating(); playBtn.setImage(UIImage(systemName: "play.fill"), for: .normal)
        case .failed:  loading.stopAnimating(); playBtn.setImage(UIImage(systemName: "play.fill"), for: .normal)
        case .ended:   loading.stopAnimating(); statusLabel.isHidden = false; statusLabel.text = "播放结束"; playBtn.setImage(UIImage(systemName: "play.fill"), for: .normal)
        case .idle: break
        }
    }
    func playerEngine(_ engine: PlayerEngine, didFail message: String) {
        statusLabel.isHidden = false
        // 明确错误 + 可操作建议；若为最终失败，归类为「全部线路不可用」
        let final = message.contains("全部") || message.contains("没有可用播放地址")
        let e: PlaybackError = final ? .allFailed(engine.sources.count, message) : .decodeFailed(message)
        statusLabel.text = "【\(e.title)】\n" + message + "\n\n建议：" + e.recovery
    }
    func playerEngine(_ engine: PlayerEngine, didSwitchTo url: PlayURL, index: Int, total: Int) {
        lineLabel.text = "线路 \(index + 1)/\(total) · \(url.name)"
        UserDefaults.standard.set(url.id, forKey: "ax.preferredLine." + anime.id)
        statusLabel.isHidden = false
        statusLabel.text = "正在加载 \(url.name)…"
    }
}
