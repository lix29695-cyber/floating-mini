import UIKit
import AVFoundation

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        configureAppearance()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { /* 音频会话失败不阻塞启动 */ }
        // 首次启动写入默认内容源配置
        _ = SourceManager.shared
        _ = CMSProvider.shared
        return true
    }

    private func configureAppearance() {
        let nav = UINavigationBar.appearance()
        let app = UINavigationBarAppearance()
        app.configureWithOpaqueBackground()
        app.backgroundColor = Theme.bg
        app.titleTextAttributes = [.foregroundColor: Theme.text, .font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        app.largeTitleTextAttributes = [.foregroundColor: Theme.text]
        nav.standardAppearance = app
        nav.scrollEdgeAppearance = app
        nav.compactAppearance = app
        nav.tintColor = Theme.accent

        let tab = UITabBar.appearance()
        let tabApp = UITabBarAppearance()
        tabApp.configureWithOpaqueBackground()
        tabApp.backgroundColor = Theme.bgElevated
        tab.standardAppearance = tabApp
        if #available(iOS 15.0, *) { tab.scrollEdgeAppearance = tabApp }
        tab.tintColor = Theme.accent
        tab.unselectedItemTintColor = Theme.textDim

        UITableView.appearance().backgroundColor = Theme.bg
        UICollectionView.appearance().backgroundColor = .clear
        UITextField.appearance().tintColor = Theme.accent
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}
