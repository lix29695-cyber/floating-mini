import UIKit

final class MainTabBarController: UITabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        viewControllers = [
            wrap(HomeViewController(), "首页", "house.fill", 0),
            wrap(CategoryViewController(), "分类", "square.grid.2x2.fill", 1),
            wrap(SearchViewController(), "搜索", "magnifyingglass", 2),
            wrap(ProfileViewController(), "我的", "person.crop.circle.fill", 3)
        ]

        // 启动即从真实内容源拉取最新元数据（CDN 契约 + AniList 实时 API）。
        // 成功后 CMSProvider 会广播 .axDataChanged，各页面自动刷新为真实封面与条目。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            CMSProvider.shared.refresh { _, _ in }
        }
    }
    private func wrap(_ vc: UIViewController, _ title: String, _ icon: String, _ tag: Int) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: icon), tag: tag)
        return n
    }
}
