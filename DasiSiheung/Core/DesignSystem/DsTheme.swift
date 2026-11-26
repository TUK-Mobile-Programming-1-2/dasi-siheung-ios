import SwiftUI
import UIKit

/// Figma 변수 컬렉션 "v3 · 야놀자형" (Light/Dark) 기반 디자인 토큰
enum DsColor {
    static let bg = Color.dynamic(light: 0xFFFFFF, dark: 0x0E0F12)
    static let surface = Color.dynamic(light: 0xF3F4F6, dark: 0x1C1E23)
    static let surfaceRaised = Color.dynamic(light: 0xFFFFFF, dark: 0x16181C)
    static let text = Color.dynamic(light: 0x111418, dark: 0xF5F6F8)
    static let textSub = Color.dynamic(light: 0x5B6270, dark: 0xA0A7B4)
    static let line = Color.dynamic(light: 0xE6E8EC, dark: 0x2C3038)
    static let lineStrong = Color.dynamic(light: 0x858C99, dark: 0x686F7C)

    static let point = Color(hex: 0xFF8C09)
    static let pointTint = Color.dynamic(light: 0xFFF1E8, dark: 0x3A2214)
    static let pointText = Color.dynamic(light: 0xA35000, dark: 0xFF8C09)
    static let onPoint = Color(hex: 0x111418)

    static let star = Color(hex: 0xFFB400)
    static let danger = Color.dynamic(light: 0xC8281C, dark: 0xFF6B5E)
    static let success = Color.dynamic(light: 0x1E7A45, dark: 0x5BD08C)
    static let warning = Color.dynamic(light: 0x8A5A00, dark: 0xF2C94C)
    static let inactive = Color.dynamic(light: 0xC4C9D0, dark: 0x4A4F59)
}

enum DsSpace {
    static let gutter: CGFloat = 16
    static let md: CGFloat = 12
    static let sm: CGFloat = 8
    static let xs: CGFloat = 4
}

enum DsRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
    }
}
