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
    }
    private func wrap(_ vc: UIViewController, _ title: String, _ icon: String, _ tag: Int) -> UINavigationController {
        vc.title = title
        let n = UINavigationController(rootViewController: vc)
        n.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: icon), tag: tag)
        return n
    }
}
