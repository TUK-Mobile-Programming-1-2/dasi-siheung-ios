import SwiftUI
import UIKit

struct DsTextStyle: Equatable, Sendable {
    let fontSize: CGFloat
    let lineHeight: CGFloat
    let weight: Font.Weight
    let tight: Bool

    var tracking: CGFloat {
        tight ? -0.01 * fontSize : 0
    }

    var uiTextStyle: UIFont.TextStyle {
        switch fontSize {
        case 26...: return .title1
        case 22..<26: return .title2
        case 20..<22: return .title3
        case 17..<20: return .headline
        case 16..<17: return .callout
        case 15..<16: return .subheadline
        case 14..<15: return .body
        case 13..<14: return .footnote
        default: return .caption1
        }
    }

    func scaledFontSize(for category: UIContentSizeCategory) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        return UIFontMetrics(forTextStyle: uiTextStyle).scaledValue(for: fontSize, compatibleWith: traits)
    }

    func scaledLineHeight(for category: UIContentSizeCategory) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        return UIFontMetrics(forTextStyle: uiTextStyle).scaledValue(for: lineHeight, compatibleWith: traits)
    }

    var font: Font {
        .system(size: fontSize, weight: weight)
    }

    var uiFontWeight: UIFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }
}

private extension UIContentSizeCategory {
    init(dynamicTypeSize: DynamicTypeSize) {
        switch dynamicTypeSize {
        case .xSmall: self = .extraSmall
        case .small: self = .small
        case .medium: self = .medium
        case .large: self = .large
        case .xLarge: self = .extraLarge
        case .xxLarge: self = .extraExtraLarge
        case .xxxLarge: self = .extraExtraExtraLarge
        case .accessibility1: self = .accessibilityMedium
        case .accessibility2: self = .accessibilityLarge
        case .accessibility3: self = .accessibilityExtraLarge
        case .accessibility4: self = .accessibilityExtraExtraLarge
        case .accessibility5: self = .accessibilityExtraExtraExtraLarge
        @unknown default: self = .large
        }
    }
}

private struct DsTypographyModifier: ViewModifier {
    let style: DsTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let category = UIContentSizeCategory(dynamicTypeSize: dynamicTypeSize)
        let scaledSize = style.scaledFontSize(for: category)
        let scaledLineHeight = style.scaledLineHeight(for: category)
        let scaledTracking = style.tight ? -0.01 * scaledSize : 0
        let systemLineHeight = UIFont.systemFont(ofSize: scaledSize, weight: style.uiFontWeight).lineHeight
        return content
            .font(.system(size: scaledSize, weight: style.weight))
            .tracking(scaledTracking)
            .lineSpacing(max(0, scaledLineHeight - systemLineHeight))
    }
}

/// v3/… 텍스트 스타일 17종 + 별칭 2종.
enum DsType {
    static let displayL = DsTextStyle(fontSize: 26, lineHeight: 34, weight: .bold, tight: false)
    static let display = DsTextStyle(fontSize: 22, lineHeight: 30, weight: .bold, tight: true)
    static let titleL = DsTextStyle(fontSize: 20, lineHeight: 28, weight: .bold, tight: false)
    static let title = DsTextStyle(fontSize: 18, lineHeight: 26, weight: .bold, tight: true)
    static let headingL = DsTextStyle(fontSize: 17, lineHeight: 24, weight: .bold, tight: false)
    static let price = DsTextStyle(fontSize: 17, lineHeight: 24, weight: .bold, tight: false)
    static let heading = DsTextStyle(fontSize: 16, lineHeight: 24, weight: .bold, tight: true)
    static let subhead = DsTextStyle(fontSize: 15, lineHeight: 22, weight: .bold, tight: false)
    static let body = DsTextStyle(fontSize: 14, lineHeight: 22, weight: .regular, tight: true)
    static let bodyStrong = DsTextStyle(fontSize: 14, lineHeight: 22, weight: .medium, tight: true)
    static let bodyMedium = bodyStrong
    static let bodyBold = DsTextStyle(fontSize: 14, lineHeight: 22, weight: .bold, tight: false)
    static let label = DsTextStyle(fontSize: 13, lineHeight: 18, weight: .medium, tight: true)
    static let labelRegular = DsTextStyle(fontSize: 13, lineHeight: 18, weight: .regular, tight: true)
    static let labelBold = DsTextStyle(fontSize: 13, lineHeight: 18, weight: .bold, tight: false)
    static let caption = DsTextStyle(fontSize: 12, lineHeight: 16, weight: .regular, tight: true)
    static let captionStrong = DsTextStyle(fontSize: 12, lineHeight: 16, weight: .medium, tight: true)
    static let captionMedium = captionStrong
    static let captionBold = DsTextStyle(fontSize: 12, lineHeight: 16, weight: .bold, tight: false)

    static let allPrimaryStyles: [(name: String, style: DsTextStyle)] = [
        ("displayL", displayL),
        ("display", display),
        ("titleL", titleL),
        ("title", title),
        ("headingL", headingL),
        ("price", price),
        ("heading", heading),
        ("subhead", subhead),
        ("body", body),
        ("bodyStrong", bodyStrong),
        ("bodyBold", bodyBold),
        ("label", label),
        ("labelRegular", labelRegular),
        ("labelBold", labelBold),
        ("caption", caption),
        ("captionStrong", captionStrong),
        ("captionBold", captionBold),
    ]
}

extension View {
    func dsTypography(_ style: DsTextStyle) -> some View {
        modifier(DsTypographyModifier(style: style))
    }
}
