import SwiftUI

/// 앱 로고 아이콘 (`AppLogo` 에셋 + 라이트/다크 대비용 배경판).
struct DsAppIcon: View {
    let size: CGFloat

    init(size: CGFloat = 56) {
        self.size = size
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8.4 * (size / 56.0))
        Image("AppLogo")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .background(DsColor.appIconPlate)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(DsColor.line, lineWidth: 1)
            )
            .accessibilityLabel("다시, 시흥")
    }
}

/// API 연동 전 임시 데이터 표시용 배너.
struct DsFakeDataBanner: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .dsTypography(DsType.caption)
            .foregroundStyle(DsColor.pointText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: DsRadius.field))
    }
}

/// 알약 형태 상태 배지.
struct DsBadge: View {
    let text: String
    let color: Color
    let background: Color

    init(_ text: String, color: Color = DsColor.text, background: Color = DsColor.surface) {
        self.text = text
        self.color = color
        self.background = background
    }

    var body: some View {
        Text(text)
            .dsTypography(DsType.captionStrong)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .frame(minHeight: 20)
            .background(background, in: Capsule())
    }
}

/// 설정·목록 그룹 소제목.
struct DsSectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .dsTypography(DsType.captionStrong)
            .foregroundStyle(DsColor.textSub)
            .padding(.bottom, 8)
    }
}

/// 1pt 가로 구분선.
struct DsDivider: View {
    let color: Color

    init(color: Color = DsColor.line) {
        self.color = color
    }

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(maxWidth: .infinity)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// 회색 면 안내 박스.
struct DsInfoBox<Content: View>: View {
    let cornerRadius: CGFloat
    let content: Content

    init(cornerRadius: CGFloat = DsRadius.card, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// 상태 화면 가운데 80×80 원형 아이콘.
struct DsHeroIcon: View {
    let icon: DsIconName
    let tint: Color
    let background: Color

    init(_ icon: DsIconName, tint: Color, background: Color) {
        self.icon = icon
        self.tint = tint
        self.background = background
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(background)
                .frame(width: 80, height: 80)
            DsIcon(icon, size: 36, color: tint)
        }
        .accessibilityHidden(true)
    }
}

/// 이름 첫 글자 또는 프로필 사진 아바타.
struct DsAvatar: View {
    let initial: String
    let size: CGFloat
    let gradient: Bool
    let photoURL: URL?

    init(initial: String, size: CGFloat, gradient: Bool = true, photoURL: URL? = nil) {
        self.initial = initial
        self.size = size
        self.gradient = gradient
        self.photoURL = photoURL
    }

    var body: some View {
        ZStack {
            if gradient {
                Circle().fill(
                    LinearGradient(
                        colors: [DsColor.avatarGradientStart, DsColor.point],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            } else {
                Circle().fill(DsColor.pointTint)
            }

            if let photoURL {
                AsyncImage(url: photoURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .accessibilityLabel("프로필 사진")
                    default:
                        initialLabel
                    }
                }
                .id(photoURL)
            } else {
                initialLabel
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private var initialLabel: some View {
        Text(initial)
            .dsTypography(size >= 80 ? DsType.displayL : DsType.titleL)
            .foregroundStyle(gradient ? DsColor.onMedia : DsColor.pointText)
    }
}

/// 설정·목록 행. 최소 높이 56pt, 선택적 구분선 및 오른쪽 trailing 뷰.
struct DsListRow<Trailing: View>: View {
    let title: String
    let subtitle: String?
    let titleColor: Color
    let value: String?
    let divider: Bool
    let onClick: (() -> Void)?
    let trailing: Trailing

    init(
        _ title: String,
        subtitle: String? = nil,
        titleColor: Color = DsColor.text,
        value: String? = nil,
        divider: Bool = true,
        onClick: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.titleColor = titleColor
        self.value = value
        self.divider = divider
        self.onClick = onClick
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            if let onClick {
                Button(action: onClick) {
                    rowContent
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            } else {
                rowContent
            }
            if divider {
                DsDivider()
            }
        }
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .dsTypography(DsType.bodyStrong)
                    .foregroundStyle(titleColor)
                if let subtitle {
                    Text(subtitle)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let value {
                Text(value)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.textSub)
            }

            if Trailing.self != EmptyView.self {
                trailing
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }
}

extension DsListRow where Trailing == DsIcon {
    init(
        _ title: String,
        subtitle: String? = nil,
        titleColor: Color = DsColor.text,
        value: String? = nil,
        divider: Bool = true,
        onClick: (() -> Void)? = nil
    ) {
        self.init(
            title,
            subtitle: subtitle,
            titleColor: titleColor,
            value: value,
            divider: divider,
            onClick: onClick
        ) {
            DsIcon(.chevronRight, size: 20, color: DsColor.textSub)
        }
    }
}

/// 원격 이미지. 로딩 중에는 `DsColor.surface`, 실패·누락 시에는 아이콘과 '이미지 없음' 안내를 표시한다.
struct DsImage<Overlay: View>: View {
    let url: URL?
    let contentDescription: String?
    let cornerRadius: CGFloat
    let overlay: Overlay

    init(
        url: URL?,
        contentDescription: String? = nil,
        cornerRadius: CGFloat = 0,
        @ViewBuilder overlay: () -> Overlay
    ) {
        self.url = url
        self.contentDescription = contentDescription
        self.cornerRadius = cornerRadius
        self.overlay = overlay()
    }

    var body: some View {
        Color.clear
            .background(DsColor.surface)
            .overlay {
                Group {
                    if let url {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .empty:
                                EmptyView()
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                            case .failure:
                                placeholderView
                            @unknown default:
                                placeholderView
                            }
                        }
                        .id(url)
                    } else {
                        placeholderView
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(contentDescription ?? "")
                .accessibilityHidden(contentDescription == nil)
            }
            .overlay {
                if Overlay.self != EmptyView.self {
                    overlay
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private var placeholderView: some View {
        GeometryReader { proxy in
            let roomy = proxy.size.width >= 72
            VStack(spacing: 6) {
                DsIcon(.image, size: roomy ? 28 : 20, color: DsColor.textSub)
                if roomy {
                    Text("이미지 없음")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .accessibilityHidden(true)
        }
    }
}

extension DsImage where Overlay == EmptyView {
    init(url: URL?, contentDescription: String? = nil, cornerRadius: CGFloat = 0) {
        self.init(url: url, contentDescription: contentDescription, cornerRadius: cornerRadius) {
            EmptyView()
        }
    }
}

/// 칩·배지 등을 가로 폭에 맞춰 자동으로 줄바꿈 배치하는 레이아웃.
struct DsFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    init(horizontalSpacing: CGFloat = 8, verticalSpacing: CGFloat = 8) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxLineWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                maxLineWidth = max(maxLineWidth, currentX - horizontalSpacing)
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
        maxLineWidth = max(maxLineWidth, max(0, currentX - horizontalSpacing))
        return CGSize(
            width: maxWidth.isFinite ? maxWidth : maxLineWidth,
            height: currentY + lineHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

/// 요약 카드 안 한 줄: 왼쪽 라벨(`caption`), 오른쪽 정렬 값(`bodyStrong` 또는 `headingL`).
struct DsKeyValueRow: View {
    let label: String
    let value: String
    let strong: Bool
    let valueColor: Color

    init(
        label: String,
        value: String,
        strong: Bool = false,
        valueColor: Color = DsColor.text
    ) {
        self.label = label
        self.value = value
        self.strong = strong
        self.valueColor = valueColor
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(value)
                .dsTypography(strong ? DsType.headingL : DsType.bodyStrong)
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 회색 면 안내(note): ⓘ 아이콘 + 안내 문구.
struct DsInfoNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            DsIcon(.info, size: 16, color: DsColor.textSub)
                .padding(.top, 1)
            Text(text)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
        .accessibilityElement(children: .combine)
    }
}
