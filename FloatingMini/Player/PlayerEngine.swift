import Foundation
import AVFoundation

protocol PlayerEngineDelegate: AnyObject {
    func playerEngine(_ engine: PlayerEngine, didUpdateTime time: Double, duration: Double)
    func playerEngine(_ engine: PlayerEngine, didChange state: PlayerEngine.State)
    func playerEngine(_ engine: PlayerEngine, didFail message: String)
    func playerEngine(_ engine: PlayerEngine, didSwitchTo url: PlayURL, index: Int, total: Int)
}

// AVPlayer 播放器模块：只负责视频解码与播放控制。
// 输入来自播放源系统的 [PlayURL]，与 CMS 内容信息完全解耦。
final class PlayerEngine {

    enum State { case idle, loading, playing, paused, failed, ended }

    let player = AVPlayer()
    weak var delegate: PlayerEngineDelegate?

    private(set) var state: State = .idle { didSet { delegate?.playerEngine(self, didChange: state) } }
    private(set) var sources: [PlayURL] = []
    private(set) var currentIndex: Int = 0
    private(set) var rate: Float = 1.0

    private var timeObserver: Any?
    private var statusObs: NSKeyValueObservation?
    private var itemEndObserver: NSObjectProtocol?
    private var startAt: Double = 0
    private var didApplyStart = false

    init() {
        let interval = CMTime(seconds: 1, preferredTimescale: 1)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            guard let self = self else { return }
            let sec = CMTimeGetSeconds(t)
            let dur = self.duration
            self.delegate?.playerEngine(self, didUpdateTime: sec, duration: dur)
        }
        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
                guard let self = self else { return }
                self.state = .ended
            }
    }

    deinit {
        if let o = timeObserver { player.removeTimeObserver(o) }
        statusObs?.invalidate()
        if let o = itemEndObserver { NotificationCenter.default.removeObserver(o) }
    }

    var duration: Double {
        guard let item = player.currentItem else { return 0 }
        let d = CMTimeGetSeconds(item.duration)
        return d.isFinite && d > 0 ? d : 0
    }
    var currentURL: PlayURL? { sources.indices.contains(currentIndex) ? sources[currentIndex] : nil }

    // 播放一个剧集（多来源，失败自动切换备用源）
    func play(sources ordered: [PlayURL], startAt seconds: Double = 0) {
        guard !ordered.isEmpty else {
            state = .failed
            delegate?.playerEngine(self, didFail: "该集没有可用播放地址。请到「我的 → 播放源管理 → 剧集地址绑定」添加你有权使用的 m3u8 / MP4 地址，或接入已授权的播放源。")
            return
        }
        sources = ordered
        currentIndex = 0
        startAt = seconds
        didApplyStart = false
        rate = 1.0
        loadCurrent()
    }

    private func loadCurrent() {
        guard let p = currentURL, let url = URL(string: p.url) else {
            tryNextSource(reason: "地址无效"); return
        }
        state = .loading
        delegate?.playerEngine(self, didSwitchTo: p, index: currentIndex, total: sources.count)
        let item = AVPlayerItem(url: url)
        statusObs?.invalidate()
        statusObs = item.observe(\.status, options: [.new, .initial]) { [weak self] it, _ in
            guard let self = self else { return }
            DispatchQueue.main.async {
                switch it.status {
                case .readyToPlay:
                    if !self.didApplyStart, self.startAt > 1 {
                        self.didApplyStart = true
                        let t = CMTime(seconds: self.startAt, preferredTimescale: 1)
                        self.player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                            self.player.play(); self.player.rate = self.rate; self.state = .playing
                        }
                    } else {
                        self.player.play(); self.player.rate = self.rate; self.state = .playing
                    }
                case .failed:
                    self.tryNextSource(reason: it.error?.localizedDescription ?? "加载失败")
                default: break
                }
            }
        }
        player.replaceCurrentItem(with: item)
    }

    private func tryNextSource(reason: String) {
        let next = currentIndex + 1
        if next < sources.count {
            currentIndex = next
            delegate?.playerEngine(self, didFail: "线路 \(currentIndex) 失败（\(reason)），正在切换备用线路 \(currentIndex + 1)/\(sources.count)…")
            loadCurrent()
        } else {
            state = .failed
            delegate?.playerEngine(self, didFail: "全部 \(sources.count) 条线路均不可用：\(reason)。请检查网络或切换内容源。")
        }
    }

    // 手动切换指定线路
    func switchTo(index: Int) {
        guard sources.indices.contains(index) else { return }
        currentIndex = index
        didApplyStart = true
        loadCurrent()
    }

    func togglePlayPause() {
        switch state {
        case .playing: player.pause(); state = .paused
        case .ended: player.seek(to: .zero); player.play(); player.rate = rate; state = .playing
        default: player.play(); player.rate = rate; state = .playing
        }
    }
    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 1),
                    toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: { _ in })
    }
    func setRate(_ r: Float) {
        rate = r
        if state == .playing { player.rate = r }
    }
    func retry() {
        guard !sources.isEmpty else { return }
        didApplyStart = true
        loadCurrent()
    }
    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        state = .idle
    }
}
