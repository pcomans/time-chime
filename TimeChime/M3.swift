import SwiftUI
import UIKit

/// Material 3 design tokens (https://m3.material.io). Color roles live in
/// M3Colors.generated.swift, produced by tools/m3-colors from the app icon's green.

/// A Material 3 color role with light and dark values.
struct M3Color {
    let light: UInt32
    let dark: UInt32

    static func adaptive(light: UInt32, dark: UInt32) -> M3Color {
        M3Color(light: light, dark: dark)
    }

    var uiColor: UIColor {
        let light = light, dark = dark
        return UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        }
    }

    var color: Color { Color(uiColor: uiColor) }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: 1)
    }
}

/// M3 type scale (size / line height / weight). The clock goes above Display Large
/// on purpose: it is the one thing on screen.
enum M3Type {
    static let clock = Font.system(size: 96, weight: .regular).monospacedDigit()
    static let headlineMedium = Font.system(size: 28, weight: .medium)      // 28/36
    static let titleLarge = Font.system(size: 22, weight: .regular)         // 22/28
    static let titleMedium = Font.system(size: 16, weight: .medium)         // 16/24
    static let bodyLarge = Font.system(size: 16, weight: .regular)          // 16/24
    static let bodyMedium = Font.system(size: 14, weight: .regular)         // 14/20
    static let labelLarge = Font.system(size: 14, weight: .medium)          // 14/20
}

/// M3 shape scale (corner radii).
enum M3Shape {
    static let large: CGFloat = 16
    static let extraLarge: CGFloat = 28
}

/// M3 Expressive large button (96pt): fully rounded at rest, morphs to a squarer
/// shape while pressed.
struct M3ExpressiveButtonStyle: ButtonStyle {
    let container: M3Color
    let content: M3Color

    func makeBody(configuration: Configuration) -> some View {
        let radius = configuration.isPressed ? M3Shape.large : 48
        configuration.label
            .foregroundStyle(content.color)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(container.color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
