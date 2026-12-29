import UIKit

// 全局视觉主题：深色沉浸式，参考成熟商业影视 App 的层级与配色。
enum Theme {
    static let bg          = UIColor(hex: "#0B0D14")
    static let bgElevated  = UIColor(hex: "#141824")
    static let card        = UIColor(hex: "#1B2030")
    static let cardHi      = UIColor(hex: "#252C42")
    static let accent      = UIColor(hex: "#FF5C8A")
    static let accent2     = UIColor(hex: "#7B6CFF")
    static let cyan        = UIColor(hex: "#37D5D6")
    static let gold        = UIColor(hex: "#FFB443")
    static let text        = UIColor(hex: "#F2F4FA")
    static let textSub     = UIColor(hex: "#9AA3B8")
    static let textDim     = UIColor(hex: "#646D84")
    static let separator   = UIColor(hex: "#242B3D")

    static let posterGradients: [[String]] = [
        ["#FF6A88", "#FF99AC"], ["#7B6CFF", "#B06CFF"],
        ["#37D5D6", "#4F9BFF"], ["#FFB443", "#FF7A45"],
        ["#43C6AC", "#191654"], ["#F761A1", "#8C1BAB"],
        ["#2E3192", "#1BFFFF"], ["#C33764", "#1D2671"]
    ]

    static func gradientColors(for key: String) -> [UIColor] {
        var h = 0
        for ch in key.unicodeScalars { h = (h &* 31 &+ Int(ch.value)) & 0x7fffffff }
        let pair = posterGradients[abs(h) % posterGradients.count]
        return pair.map { UIColor(hex: $0) }
    }
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 6 {
            let r = CGFloat((v >> 16) & 0xff) / 255
            let g = CGFloat((v >> 8) & 0xff) / 255
            let b = CGFloat(v & 0xff) / 255
            self.init(red: r, green: g, blue: b, alpha: 1)
        } else { self.init(white: 0.3, alpha: 1) }
    }
}

extension UIView {
    func applyCardStyle(radius: CGFloat = 14) {
        backgroundColor = Theme.card
        layer.cornerRadius = radius
        layer.masksToBounds = true
    }
    @discardableResult
    func addGradient(_ colors: [UIColor], start: CGPoint = CGPoint(x: 0, y: 0), end: CGPoint = CGPoint(x: 1, y: 1)) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.colors = colors.map { $0.cgColor }
        g.startPoint = start
        g.endPoint = end
        layer.insertSublayer(g, at: 0)
        return g
    }
}

extension UIViewController {
    func ax_navTitle(_ t: String) {
        title = t
        navigationController?.navigationBar.titleTextAttributes = [.foregroundColor: Theme.text]
    }
    func ax_alert(_ title: String, _ message: String, actions: [UIAlertAction]? = nil) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if let acts = actions, !acts.isEmpty { acts.forEach { a.addAction($0) } }
        else { a.addAction(UIAlertAction(title: "好", style: .default)) }
        present(a, animated: true)
    }
}

func ax_ok(_ title: String = "好") -> UIAlertAction { UIAlertAction(title: title, style: .default) }
