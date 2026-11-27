import SwiftUI

/// 내 활동 상단 3탭(`신청 내역`, `찜한 공간`, `내 후기`).
struct ActivityTabs: View {
    let selected: ActivityTab
    let onSelect: (ActivityTab) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(ActivityTab.allCases) { tab in
                    let isSelected = tab == selected
                    Button {
                        onSelect(tab)
                    } label: {
                        ZStack(alignment: .bottom) {
                            Text(tab.title)
                                .dsTypography(isSelected ? DsType.heading : DsType.body)
                                .foregroundStyle(isSelected ? DsColor.text : DsColor.textSub)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 48)

                            if isSelected {
                                Rectangle()
                                    .fill(DsColor.text)
                                    .frame(height: 2)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .background(DsColor.bg)

            DsDivider()
        }
    }
}

enum ActivityCardButtonStyle: Sendable {
    case primary
    case outline
}

/// 카드 내부 CTA 버튼(최소 높이 48pt).
struct ActivityCardButton: View {
    let label: String
    let style: ActivityCardButtonStyle
    let textStyle: DsTextStyle
    let textColor: Color?
    let cornerRadius: CGFloat
    let action: () -> Void

    init(
        _ label: String,
        style: ActivityCardButtonStyle = .outline,
        textStyle: DsTextStyle = DsType.captionBold,
        textColor: Color? = nil,
        cornerRadius: CGFloat = 12,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.style = style
        self.textStyle = textStyle
        self.textColor = textColor
        self.cornerRadius = cornerRadius
        self.action = action
    }

    private var background: Color {
        switch style {
        case .primary: return DsColor.point
        case .outline: return DsColor.surfaceRaised
        }
    }

    private var defaultForeground: Color {
        switch style {
        case .primary: return DsColor.onPoint
        case .outline: return DsColor.text
        }
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .dsTypography(textStyle)
                .foregroundStyle(textColor ?? defaultForeground)
                .lineLimit(1)
                .padding(.horizontal, DsSpace.gutter)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay {
                    if style == .outline {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: cornerRadius))
    }
}

/// 신청 상태 알약 배지.
struct ActivityStatusPill: View {
    let text: String
    let background: Color
    let color: Color

    init(_ text: String, background: Color, color: Color) {
        self.text = text
        self.background = background
        self.color = color
    }

    var body: some View {
        Text(text)
            .dsTypography(DsType.captionBold)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(background, in: Capsule())
    }
}

/// 별점 5개 + 점수(`5.0`) 표시 줄.
struct ActivityStarRow: View {
    let rating: Int
    let size: CGFloat

    init(rating: Int, size: CGFloat = 16) {
        self.rating = rating
        self.size = size
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                DsIcon(
                    index <= rating ? .starFill : .star,
                    size: size,
                    color: index <= rating ? DsColor.star : DsColor.line
                )
            }
            Text(" \(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), Double(rating)))")
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("별점 \(rating)점")
    }
}
