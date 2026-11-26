import SwiftUI
import UIKit

/// Colors, sizes and motion. The keyboard metrics come from pip-keyboard (MIT); the warm palette is Hybrid Lingo's own.
enum Theme {
    /// Warm palette: chili red, tangerine, sunshine and plum on cream. Light and dark.
    enum Color {
        static let chili = dynamic(0xF2462E, 0xFF6A4D)
        static let chiliDeep = dynamic(0xC7321F, 0xE2482F)
        static let tangerine = dynamic(0xFF8A1F, 0xFF9C3D)
        static let sunshine = dynamic(0xFFC53D, 0xFFCF5C)
        static let berry = dynamic(0xC2185B, 0xF0628F)
        static let ink = dynamic(0x3A1F2B, 0xFBEFE6)
        static let ink2 = dynamic(0x7A5A63, 0xC9B3AE)
        static let cream = dynamic(0xFFF6EC, 0x1F1418)
        static let card = dynamic(0xFFFFFF, 0x33232A)
        static let cardEdge = dynamic(0xF1DCCB, 0x4A3138)
        static let slot = dynamic(0xF7E7D8, 0x412C33)
        static let rightBar = dynamic(0xFFF0C9, 0x4A3A1C)
        static let wrongBar = dynamic(0xFCE1E8, 0x4A1F2C)

        static func dynamic(_ light: UInt32, _ dark: UInt32) -> SwiftUI.Color {
            SwiftUI.Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
        }
    }

    /// The iOS 26 system keyboard replica, measured in pip-keyboard on the iPhone 17 Pro simulator.
    enum SystemKeyboard {
        struct Palette {
            let bed: SwiftUI.Color, key: SwiftUI.Color, keyPressed: SwiftUI.Color, label: SwiftUI.Color
            let secondaryLabel: SwiftUI.Color, accent: SwiftUI.Color
        }
        static let light = Palette(bed: SwiftUI.Color(hex: 0xE2E4E7), key: .white, keyPressed: SwiftUI.Color(hex: 0xB9BDC6),
                                   label: .black, secondaryLabel: SwiftUI.Color(hex: 0x6E6E73), accent: SwiftUI.Color(hex: 0xFF8A1F))
        static let dark = Palette(bed: SwiftUI.Color(hex: 0x171717), key: SwiftUI.Color(hex: 0x3D3D3D), keyPressed: SwiftUI.Color(hex: 0x6A6A6A),
                                  label: .white, secondaryLabel: SwiftUI.Color(hex: 0x98989D), accent: SwiftUI.Color(hex: 0xFF9C3D))

        static let sideInset: CGFloat = 6.5
        static let keyGap: CGFloat = 6
        static let barHeight: CGFloat = 51.33
        static let cornerRadius: CGFloat = 8.5

        struct Sizes {
            let keyHeight: CGFloat, rowGap: CGFloat, bottomInset: CGFloat
            let wideKey: CGFloat, modeKey: CGFloat, returnKey: CGFloat
        }
        static func sizes(for width: CGFloat) -> Sizes {
            func at(_ points: [(CGFloat, CGFloat)]) -> CGFloat {
                guard let first = points.first, let last = points.last else { return 0 }
                if width <= first.0 { return first.1 }
                if width >= last.0 { return last.1 }
                let i = points.firstIndex { $0.0 >= width }!
                let (w0, v0) = points[i - 1], (w1, v1) = points[i]
                return v0 + (v1 - v0) * (width - w0) / (w1 - w0)
            }
            return Sizes(keyHeight: at([(375, 42), (393, 43), (402, 43), (440, 45)]),
                         rowGap: at([(375, 12), (393, 11)]),
                         bottomInset: at([(375, 4.33), (393, 3.33), (402, 3.33), (440, 5)]),
                         wideKey: at([(375, 41.83), (393, 44.16), (402, 45.5), (440, 50.16)]),
                         modeKey: at([(375, 39.83), (402, 43.5), (440, 48.16)]),
                         returnKey: at([(375, 85.83), (402, 93.2), (440, 102.5)]))
        }
        static let current = sizes(for: UIScreen.main.bounds.width)
        static var height: CGFloat { barHeight + 4 * current.keyHeight + 3 * current.rowGap + current.bottomInset }
        /// The keyboard while a lesson is open.
        static let lessonHeight: CGFloat = 430

        static let letter = SwiftUI.Font.system(size: 22.5, weight: .regular)
        static let mode = SwiftUI.Font.system(size: 17, weight: .regular)
        static let smallMode = SwiftUI.Font.system(size: 13, weight: .regular)
        static let icon = SwiftUI.Font.system(size: 18, weight: .regular)
        static let callout = SwiftUI.Font.system(size: 40, weight: .regular)
    }

    enum Font {
        static func rounded(_ size: CGFloat, _ weight: SwiftUI.Font.Weight = .semibold) -> SwiftUI.Font {
            .system(size: size, weight: weight, design: .rounded)
        }
    }

    enum Motion {
        static let fly = Animation.spring(response: 0.42, dampingFraction: 0.68)
        static let panel = Animation.spring(response: 0.5, dampingFraction: 0.82)
        static let bar = Animation.spring(response: 0.45, dampingFraction: 0.78)
        static let squash = Animation.spring(response: 0.32, dampingFraction: 0.5)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
