import SwiftUI
import UIKit

struct DsRGBA: Equatable, Sendable {
    let hex: UInt32
    let alpha: Double

    init(hex: UInt32, alpha: Double = 1.0) {
        self.hex = hex
        self.alpha = alpha
    }

    var color: Color {
        Color(hex: hex, alpha: alpha)
    }

    /// Relative sRGB luminance matching WCAG 2.x and Jetpack Compose `Color.luminance()`.
    var luminance: Double {
        func linearize(_ channel: UInt32) -> Double {
            let component = Double(channel & 0xFF) / 255.0
            return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        let red = linearize(hex >> 16)
        let green = linearize(hex >> 8)
        let blue = linearize(hex)
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }
}

struct DsCategoryPalette: Equatable, Sendable {
    let exhibit: DsRGBA
    let workshop: DsRGBA
    let photo: DsRGBA
    let meetup: DsRGBA
    let lecture: DsRGBA
    let party: DsRGBA
    let outdoor: DsRGBA
    let map: DsRGBA
}

struct DsColorPalette: Equatable, Sendable {
    let bg: DsRGBA
    let surface: DsRGBA
    let surfaceRaised: DsRGBA
    let text: DsRGBA
    let textSub: DsRGBA
    let line: DsRGBA
    let lineStrong: DsRGBA
    let point: DsRGBA
    let pointTint: DsRGBA
    let pointText: DsRGBA
    let onPoint: DsRGBA
    let star: DsRGBA
    let danger: DsRGBA
    let onDanger: DsRGBA
    let toastBg: DsRGBA
    let toastText: DsRGBA
    let toastSub: DsRGBA
    let toastLine: DsRGBA
    let scrim: DsRGBA
    let shade: DsRGBA
    let onMedia: DsRGBA
    let onMediaSub: DsRGBA
    let success: DsRGBA
    let warning: DsRGBA
    let inactive: DsRGBA
    let warningPanel: DsRGBA
    let warningLine: DsRGBA
    let warningText: DsRGBA
    let skeleton: DsRGBA
    let skeletonShine: DsRGBA
    let appIconPlate: DsRGBA
    let pressOverlay: DsRGBA
    let category: DsCategoryPalette

    static func wcagContrast(_ a: DsRGBA, _ b: DsRGBA) -> Double {
        let lumA = a.luminance
        let lumB = b.luminance
        return (max(lumA, lumB) + 0.05) / (min(lumA, lumB) + 0.05)
    }

    static let light = DsColorPalette(
        bg: DsRGBA(hex: 0xFFFFFF),
        surface: DsRGBA(hex: 0xF3F4F6),
        surfaceRaised: DsRGBA(hex: 0xFFFFFF),
        text: DsRGBA(hex: 0x111418),
        textSub: DsRGBA(hex: 0x5B6270),
        line: DsRGBA(hex: 0xE6E8EC),
        lineStrong: DsRGBA(hex: 0x858C99),
        point: DsRGBA(hex: 0xFF8C09),
        pointTint: DsRGBA(hex: 0xFFF1E8),
        pointText: DsRGBA(hex: 0xA35000),
        onPoint: DsRGBA(hex: 0x111418),
        star: DsRGBA(hex: 0xFFB400),
        danger: DsRGBA(hex: 0xC8281C),
        onDanger: DsRGBA(hex: 0xFFFFFF),
        toastBg: DsRGBA(hex: 0xFFFFFF),
        toastText: DsRGBA(hex: 0x111418),
        toastSub: DsRGBA(hex: 0x5B616E),
        toastLine: DsRGBA(hex: 0xE3E6EB),
        scrim: DsRGBA(hex: 0x000000, alpha: Double(0x73) / 255.0),
        shade: DsRGBA(hex: 0x000000, alpha: Double(0x4D) / 255.0),
        onMedia: DsRGBA(hex: 0xFFFFFF),
        onMediaSub: DsRGBA(hex: 0xFFFFFF, alpha: Double(0xBF) / 255.0),
        success: DsRGBA(hex: 0x1E7A45),
        warning: DsRGBA(hex: 0x8A5A00),
        inactive: DsRGBA(hex: 0xC4C9D0),
        warningPanel: DsRGBA(hex: 0xFFFFFF, alpha: Double(0xB3) / 255.0),
        warningLine: DsRGBA(hex: 0xF1E3B8),
        warningText: DsRGBA(hex: 0x5C4300),
        skeleton: DsRGBA(hex: 0xEEF0F3),
        skeletonShine: DsRGBA(hex: 0xF8F9FA),
        appIconPlate: DsRGBA(hex: 0xFFFFFF),
        pressOverlay: DsRGBA(hex: 0x000000, alpha: 0.08),
        category: DsCategoryPalette(
            exhibit: DsRGBA(hex: 0x3B5BDB),
            workshop: DsRGBA(hex: 0xB7791F),
            photo: DsRGBA(hex: 0x5F3DC4),
            meetup: DsRGBA(hex: 0xC92A4A),
            lecture: DsRGBA(hex: 0x2B8A3E),
            party: DsRGBA(hex: 0xC2255C),
            outdoor: DsRGBA(hex: 0x37853A),
            map: DsRGBA(hex: 0x1C7ED6)
        )
    )

    static let dark = DsColorPalette(
        bg: DsRGBA(hex: 0x0E0F12),
        surface: DsRGBA(hex: 0x1C1E23),
        surfaceRaised: DsRGBA(hex: 0x16181C),
        text: DsRGBA(hex: 0xF5F6F8),
        textSub: DsRGBA(hex: 0xA0A7B4),
        line: DsRGBA(hex: 0x2C3038),
        lineStrong: DsRGBA(hex: 0x686F7C),
        point: DsRGBA(hex: 0xFF8C09),
        pointTint: DsRGBA(hex: 0x3A2214),
        pointText: DsRGBA(hex: 0xFF8C09),
        onPoint: DsRGBA(hex: 0x111418),
        star: DsRGBA(hex: 0xFFB400),
        danger: DsRGBA(hex: 0xFF6B5E),
        onDanger: DsRGBA(hex: 0x111418),
        toastBg: DsRGBA(hex: 0x2C2F36),
        toastText: DsRGBA(hex: 0xF3F4F6),
        toastSub: DsRGBA(hex: 0xA9AFB9),
        toastLine: DsRGBA(hex: 0x40444D),
        scrim: DsRGBA(hex: 0x000000, alpha: Double(0x8C) / 255.0),
        shade: DsRGBA(hex: 0x000000, alpha: Double(0x4D) / 255.0),
        onMedia: DsRGBA(hex: 0xFFFFFF),
        onMediaSub: DsRGBA(hex: 0xFFFFFF, alpha: Double(0xBF) / 255.0),
        success: DsRGBA(hex: 0x5BD08C),
        warning: DsRGBA(hex: 0xF2C94C),
        inactive: DsRGBA(hex: 0x4A4F59),
        warningPanel: DsRGBA(hex: 0x141518, alpha: Double(0xB3) / 255.0),
        warningLine: DsRGBA(hex: 0x3D3418),
        warningText: DsRGBA(hex: 0xE8D9A8),
        skeleton: DsRGBA(hex: 0x2A2D33),
        skeletonShine: DsRGBA(hex: 0x363A42),
        appIconPlate: DsRGBA(hex: 0xF5F6F8),
        pressOverlay: DsRGBA(hex: 0xFFFFFF, alpha: 0.08),
        category: DsCategoryPalette(
            exhibit: DsRGBA(hex: 0x899DE9),
            workshop: DsRGBA(hex: 0xD4AF79),
            photo: DsRGBA(hex: 0x9F8BDC),
            meetup: DsRGBA(hex: 0xDF7F92),
            lecture: DsRGBA(hex: 0x80B98B),
            party: DsRGBA(hex: 0xDA7C9D),
            outdoor: DsRGBA(hex: 0x87B689),
            map: DsRGBA(hex: 0x77B2E6)
        )
    )
}

/// Figma 변수 컬렉션 "v3 · 야놀자형" (Light/Dark) 기반 디자인 토큰
enum DsColor {
    static let bg = Color.dynamic(DsColorPalette.light.bg, DsColorPalette.dark.bg)
    static let surface = Color.dynamic(DsColorPalette.light.surface, DsColorPalette.dark.surface)
    static let surfaceRaised = Color.dynamic(DsColorPalette.light.surfaceRaised, DsColorPalette.dark.surfaceRaised)
    static let text = Color.dynamic(DsColorPalette.light.text, DsColorPalette.dark.text)
    static let textSub = Color.dynamic(DsColorPalette.light.textSub, DsColorPalette.dark.textSub)
    static let line = Color.dynamic(DsColorPalette.light.line, DsColorPalette.dark.line)
    static let lineStrong = Color.dynamic(DsColorPalette.light.lineStrong, DsColorPalette.dark.lineStrong)

    static let point = DsColorPalette.light.point.color
    static let pointTint = Color.dynamic(DsColorPalette.light.pointTint, DsColorPalette.dark.pointTint)
    static let pointText = Color.dynamic(DsColorPalette.light.pointText, DsColorPalette.dark.pointText)
    static let onPoint = DsColorPalette.light.onPoint.color

    static let star = DsColorPalette.light.star.color
    static let danger = Color.dynamic(DsColorPalette.light.danger, DsColorPalette.dark.danger)
    static let onDanger = Color.dynamic(DsColorPalette.light.onDanger, DsColorPalette.dark.onDanger)

    static let toastBg = Color.dynamic(DsColorPalette.light.toastBg, DsColorPalette.dark.toastBg)
    static let toastText = Color.dynamic(DsColorPalette.light.toastText, DsColorPalette.dark.toastText)
    static let toastSub = Color.dynamic(DsColorPalette.light.toastSub, DsColorPalette.dark.toastSub)
    static let toastLine = Color.dynamic(DsColorPalette.light.toastLine, DsColorPalette.dark.toastLine)

    static let scrim = Color.dynamic(DsColorPalette.light.scrim, DsColorPalette.dark.scrim)
    static let shade = DsColorPalette.light.shade.color
    static let onMedia = DsColorPalette.light.onMedia.color
    static let onMediaSub = DsColorPalette.light.onMediaSub.color

    static let success = Color.dynamic(DsColorPalette.light.success, DsColorPalette.dark.success)
    static let warning = Color.dynamic(DsColorPalette.light.warning, DsColorPalette.dark.warning)
    static let inactive = Color.dynamic(DsColorPalette.light.inactive, DsColorPalette.dark.inactive)

    static let warningPanel = Color.dynamic(DsColorPalette.light.warningPanel, DsColorPalette.dark.warningPanel)
    static let warningLine = Color.dynamic(DsColorPalette.light.warningLine, DsColorPalette.dark.warningLine)
    static let warningText = Color.dynamic(DsColorPalette.light.warningText, DsColorPalette.dark.warningText)

    static let skeleton = Color.dynamic(DsColorPalette.light.skeleton, DsColorPalette.dark.skeleton)
    static let skeletonShine = Color.dynamic(DsColorPalette.light.skeletonShine, DsColorPalette.dark.skeletonShine)
    static let appIconPlate = Color.dynamic(DsColorPalette.light.appIconPlate, DsColorPalette.dark.appIconPlate)
    static let pressOverlay = Color.dynamic(DsColorPalette.light.pressOverlay, DsColorPalette.dark.pressOverlay)
    static let avatarGradientStart = Color(hex: 0xFFB27A)

    enum Category {
        static let exhibit = Color.dynamic(DsColorPalette.light.category.exhibit, DsColorPalette.dark.category.exhibit)
        static let workshop = Color.dynamic(DsColorPalette.light.category.workshop, DsColorPalette.dark.category.workshop)
        static let photo = Color.dynamic(DsColorPalette.light.category.photo, DsColorPalette.dark.category.photo)
        static let meetup = Color.dynamic(DsColorPalette.light.category.meetup, DsColorPalette.dark.category.meetup)
        static let lecture = Color.dynamic(DsColorPalette.light.category.lecture, DsColorPalette.dark.category.lecture)
        static let party = Color.dynamic(DsColorPalette.light.category.party, DsColorPalette.dark.category.party)
        static let outdoor = Color.dynamic(DsColorPalette.light.category.outdoor, DsColorPalette.dark.category.outdoor)
        static let map = Color.dynamic(DsColorPalette.light.category.map, DsColorPalette.dark.category.map)
    }
}

enum DsSpace {
    static let gutter: CGFloat = 16
    static let md: CGFloat = 12
    static let sm: CGFloat = 8
    static let xs: CGFloat = 4
}

enum DsRadius {
    static let sm: CGFloat = 14
    static let card: CGFloat = 18
    static let field: CGFloat = 10
    static let pill: CGFloat = 999
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static func dynamic(
        light: UInt32,
        lightAlpha: CGFloat = 1.0,
        dark: UInt32,
        darkAlpha: CGFloat = 1.0
    ) -> Color {
        Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            let alpha = isDark ? darkAlpha : lightAlpha
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha
            )
        })
    }

    fileprivate static func dynamic(_ light: DsRGBA, _ dark: DsRGBA) -> Color {
        dynamic(
            light: light.hex,
            lightAlpha: CGFloat(light.alpha),
            dark: dark.hex,
            darkAlpha: CGFloat(dark.alpha)
        )
    }
}
