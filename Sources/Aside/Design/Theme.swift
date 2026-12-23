import SwiftUI
import UIKit

extension Color {
    static let ground = Color(light: 0xECECED, dark: 0x17181A)
    static let ink = Color(light: 0x161718, dark: 0xF1F1F2)
    static let quiet = Color(light: 0x5C5E62, dark: 0xA4A7AB)
    static let soft = Color(light: 0xDCDCDE, dark: 0x2B2D30)

    private init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        let part = { (shift: UInt32) in CGFloat((rgb >> shift) & 0xFF) / 255 }
        self.init(red: part(16), green: part(8), blue: part(0), alpha: 1)
    }
}

enum Face: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold" }

extension Font {
    static func host(_ size: CGFloat, _ weight: Face = .regular, like style: TextStyle = .body) -> Font {
        .custom("AsideHost-\(weight.rawValue)", size: size, relativeTo: style)
    }

    static let title28 = host(28, .medium, like: .title)
    static let sentence = host(27, like: .title)
    static let heading = host(20, .semibold, like: .title3)
    static let body17 = host(17)
    static let strong17 = host(17, .semibold)
    static let small14 = host(14, like: .footnote)
}

extension Animation {
    static let settle = Animation.spring(duration: 0.5, bounce: 0.12)
    static let slosh = Animation.spring(duration: 0.8, bounce: 0.62)
    static let page = Animation.spring(duration: 0.45, bounce: 0.06)
}
