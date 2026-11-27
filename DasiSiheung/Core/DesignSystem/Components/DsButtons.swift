import SwiftUI

enum DsButtonStyle: Sendable {
    case primary
    case secondary
    case ghost
}

struct DsSpinner: View {
    private let size: CGFloat
    private let color: Color
    private let lineWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    init(
        size: CGFloat = 22,
        color: Color = DsColor.onPoint,
        lineWidth: CGFloat = 2
    ) {
        self.size = size
        self.color = color
        self.lineWidth = lineWidth
    }

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(isSpinning ? 360 : 0))
            .onAppear {
                startAnimationIfAllowed()
            }
            .onChange(of: reduceMotion) { _, newValue in
                if newValue {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isSpinning = false
                    }
                } else {
                    startAnimationIfAllowed()
                }
            }
    }

    private func startAnimationIfAllowed() {
        guard !reduceMotion else { return }
        isSpinning = false
        withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) {
            isSpinning = true
        }
    }
}

struct DsPressButtonStyle: ButtonStyle {
    private let cornerRadius: CGFloat

    init(cornerRadius: CGFloat = DsRadius.sm) {
        self.cornerRadius = cornerRadius
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(DsColor.pressOverlay)
                    .opacity(configuration.isPressed ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// v3/Button. 높이 52, 모서리 14. Primary 라벨은 Bold 16.
struct DsButton: View {
    private let label: String
    private let style: DsButtonStyle
    private let enabled: Bool
    private let destructive: Bool
    private let loading: Bool
    private let labelTypography: DsTextStyle?
    private let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        _ label: String,
        style: DsButtonStyle = .primary,
        enabled: Bool = true,
        destructive: Bool = false,
        loading: Bool = false,
        labelTypography: DsTextStyle? = nil,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.style = style
        self.enabled = enabled
        self.destructive = destructive
        self.loading = loading
        self.labelTypography = labelTypography
        self.action = action
    }

    private var baseColors: (background: Color, foreground: Color) {
        if destructive {
            return (DsColor.danger, DsColor.onDanger)
        }
        switch style {
        case .primary:
            return (DsColor.point, DsColor.onPoint)
        case .secondary:
            return (DsColor.surfaceRaised, DsColor.text)
        case .ghost:
            return (.clear, DsColor.text)
        }
    }

    private var effectiveBackground: Color {
        let base = baseColors.background
        guard !enabled else { return base }
        return (style == .primary || destructive) ? base.opacity(0.4) : base
    }

    private var effectiveForeground: Color {
        let base = baseColors.foreground
        return enabled ? base : base.opacity(0.4)
    }

    var body: some View {
        Button(action: action) {
            Group {
                if loading {
                    DsSpinner(size: 22, color: effectiveForeground, lineWidth: 2)
                } else {
                    Text(label)
                        .dsTypography(labelTypography ?? DsType.heading)
                        .foregroundStyle(effectiveForeground)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize || labelTypography != nil ? nil : 1)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, labelTypography == nil ? 0 : 8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? 10 : 0)
            .frame(minHeight: 52)
            .background(effectiveBackground)
            .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            .overlay {
                if style == .secondary && !destructive {
                    RoundedRectangle(cornerRadius: DsRadius.sm)
                        .strokeBorder(DsColor.line, lineWidth: 1)
                }
            }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .disabled(!enabled || loading)
        .accessibilityLabel(label)
    }
}

/// v3/Button Primary.
struct DsPrimaryButton: View {
    private let label: String
    private let enabled: Bool
    private let loading: Bool
    private let action: () -> Void

    init(
        _ label: String,
        enabled: Bool = true,
        loading: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.enabled = enabled
        self.loading = loading
        self.action = action
    }

    var body: some View {
        DsButton(
            label,
            style: .primary,
            enabled: enabled,
            loading: loading,
            action: action
        )
    }
}

/// btn-outline small.
struct DsOutlineButton: View {
    private let label: String
    private let enabled: Bool
    private let action: () -> Void

    init(
        _ label: String,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .dsTypography(DsType.captionMedium)
                .foregroundStyle(enabled ? DsColor.text : DsColor.textSub)
                .padding(.horizontal, DsSpace.gutter)
                .frame(minHeight: 38)
                .background(DsColor.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: DsRadius.field))
                .overlay {
                    RoundedRectangle(cornerRadius: DsRadius.field)
                        .strokeBorder(DsColor.line, lineWidth: 1)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.field))
        .disabled(!enabled)
    }
}

/// v3/Button 의 작은 변형. 최소 48×48 터치 영역.
struct DsCompactButton: View {
    private let label: String
    private let style: DsButtonStyle
    private let enabled: Bool
    private let destructive: Bool
    private let action: () -> Void

    init(
        _ label: String,
        style: DsButtonStyle = .secondary,
        enabled: Bool = true,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.style = style
        self.enabled = enabled
        self.destructive = destructive
        self.action = action
    }

    private var baseColors: (background: Color, foreground: Color) {
        switch style {
        case .primary:
            return destructive ? (DsColor.danger, DsColor.onDanger) : (DsColor.point, DsColor.onPoint)
        case .secondary:
            return (DsColor.surfaceRaised, destructive ? DsColor.danger : DsColor.text)
        case .ghost:
            return (.clear, destructive ? DsColor.danger : DsColor.text)
        }
    }

    private var effectiveBackground: Color {
        let base = baseColors.background
        if enabled || style != .primary {
            return base
        }
        return base.opacity(0.4)
    }

    private var effectiveForeground: Color {
        let base = baseColors.foreground
        return enabled ? base : base.opacity(0.4)
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .dsTypography(DsType.bodyBold)
                .foregroundStyle(effectiveForeground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, DsSpace.sm)
                .frame(minWidth: 48, minHeight: 48)
                .background(effectiveBackground)
                .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
                .overlay {
                    if style == .secondary {
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .disabled(!enabled)
    }
}

/// 아이콘만 있는 버튼. 터치 영역 48×48, accessibilityLabel 필수.
struct DsIconButton: View {
    private let icon: DsIconName
    private let accessibilityLabel: String
    private let tint: Color
    private let iconSize: CGFloat
    private let action: () -> Void

    init(
        _ icon: DsIconName,
        accessibilityLabel: String,
        tint: Color = DsColor.text,
        iconSize: CGFloat = 24,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.accessibilityLabel = accessibilityLabel
        self.tint = tint
        self.iconSize = iconSize
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            DsIcon(icon, size: iconSize, color: tint)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel(accessibilityLabel)
    }
}

/// v3/BottomCTA. 화면 하단 고정 버튼 영역(위 12 · 좌우 16 · 아래 24).
struct DsBottomCta<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: DsSpace.sm) {
            content
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .padding(.horizontal, DsSpace.gutter)
        .padding(.bottom, 24)
        .background(DsColor.bg.ignoresSafeArea(edges: .bottom))
    }
}
