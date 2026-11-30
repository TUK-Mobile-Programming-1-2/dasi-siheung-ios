import SwiftUI

/// 상태 화면 톤.
enum DsStatusTone: Sendable {
    case positive
    case negative
    case neutral
}

/// 가운데 정렬 상태 본문. 남는 높이에 가운데 배치되며 텍스트가 커지면 스크롤된다.
struct DsStatusBody<Action: View>: View {
    let icon: DsIconName
    let tint: Color
    let background: Color
    let title: String
    let message: String?
    let action: Action

    init(
        icon: DsIconName,
        tint: Color,
        background: Color,
        title: String,
        message: String? = nil,
        @ViewBuilder action: () -> Action
    ) {
        self.icon = icon
        self.tint = tint
        self.background = background
        self.title = title
        self.message = message
        self.action = action()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            statusContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            ScrollView {
                statusContent
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var statusContent: some View {
        VStack(spacing: 0) {
            DsHeroIcon(icon, tint: tint, background: background)
            Spacer().frame(height: 16)
            Text(title)
                .dsTypography(DsType.title)
                .foregroundStyle(DsColor.text)
                .multilineTextAlignment(.center)
            if let message {
                Spacer().frame(height: 8)
                Text(message)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
                    .multilineTextAlignment(.center)
            }
            if Action.self != EmptyView.self {
                Spacer().frame(height: 16)
                action
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 32)
    }
}

extension DsStatusBody where Action == EmptyView {
    init(
        icon: DsIconName,
        tint: Color,
        background: Color,
        title: String,
        message: String? = nil
    ) {
        self.init(
            icon: icon,
            tint: tint,
            background: background,
            title: title,
            message: message
        ) {
            EmptyView()
        }
    }
}

/// 결과·안내 화면(저장 완료, 실패, 로그인 만료 등).
struct DsStatusScreen: View {
    let topTitle: String
    let icon: DsIconName
    let tone: DsStatusTone
    let title: String
    let message: String
    let primaryLabel: String?
    let onPrimary: () -> Void
    let onBack: (() -> Void)?
    let secondaryLabel: String?
    let onSecondary: () -> Void

    init(
        topTitle: String,
        icon: DsIconName,
        tone: DsStatusTone,
        title: String,
        message: String,
        primaryLabel: String? = nil,
        onPrimary: @escaping () -> Void = {},
        onBack: (() -> Void)? = nil,
        secondaryLabel: String? = nil,
        onSecondary: @escaping () -> Void = {}
    ) {
        self.topTitle = topTitle
        self.icon = icon
        self.tone = tone
        self.title = title
        self.message = message
        self.primaryLabel = primaryLabel
        self.onPrimary = onPrimary
        self.onBack = onBack
        self.secondaryLabel = secondaryLabel
        self.onSecondary = onSecondary
    }

    private var iconColors: (tint: Color, background: Color) {
        switch tone {
        case .positive:
            return (DsColor.point, DsColor.pointTint)
        case .negative:
            return (DsColor.danger, DsColor.surface)
        case .neutral:
            return (DsColor.textSub, DsColor.surface)
        }
    }

    var body: some View {
        let colors = iconColors
        if let primaryLabel {
            DsSubScreen(
                title: topTitle,
                onBack: onBack,
                interceptBack: onBack != nil,
                scroll: false,
                bottomBar: {
                    DsButton(primaryLabel) {
                        onPrimary()
                    }
                    if let secondaryLabel {
                        DsButton(secondaryLabel, style: .ghost) {
                            onSecondary()
                        }
                    }
                }
            ) {
                DsStatusBody(
                    icon: icon,
                    tint: colors.tint,
                    background: colors.background,
                    title: title,
                    message: message
                )
            }
        } else {
            DsSubScreen(title: topTitle, onBack: onBack, interceptBack: onBack != nil, scroll: false) {
                DsStatusBody(
                    icon: icon,
                    tint: colors.tint,
                    background: colors.background,
                    title: title,
                    message: message
                )
            }
        }
    }
}

/// COM-404 없는 페이지. 돌아가는 길만 제공한다.
struct DsNotFoundScreen: View {
    let topTitle: String
    let onBack: () -> Void
    let title: String
    let message: String
    let backLabel: String

    init(
        topTitle: String,
        onBack: @escaping () -> Void,
        title: String = "페이지를 찾을 수 없어요",
        message: String = "삭제되었거나 더 이상 볼 수 없는 페이지예요.",
        backLabel: String = "이전 화면으로"
    ) {
        self.topTitle = topTitle
        self.onBack = onBack
        self.title = title
        self.message = message
        self.backLabel = backLabel
    }

    var body: some View {
        DsStatusScreen(
            topTitle: topTitle,
            icon: .info,
            tone: .neutral,
            title: title,
            message: message,
            primaryLabel: backLabel,
            onPrimary: onBack,
            onBack: onBack
        )
    }
}

/// 불러오기 실패 상태 화면 조각.
struct DsErrorState: View {
    let message: String?
    let title: String
    let onRetry: (() -> Void)?
    let retryLabel: String
    let retryEnabled: Bool
    let secondaryLabel: String?
    let onSecondary: (() -> Void)?
    private let secondaryView: AnyView?

    init(
        message: String? = nil,
        title: String = "불러오지 못했어요",
        onRetry: (() -> Void)? = nil,
        retryLabel: String = "다시 시도",
        retryEnabled: Bool = true,
        secondaryLabel: String? = nil,
        onSecondary: (() -> Void)? = nil
    ) {
        self.message = message
        self.title = title
        self.onRetry = onRetry
        self.retryLabel = retryLabel
        self.retryEnabled = retryEnabled
        self.secondaryLabel = secondaryLabel
        self.onSecondary = onSecondary
        self.secondaryView = nil
    }

    init<SecondaryAction: View>(
        message: String? = nil,
        title: String = "불러오지 못했어요",
        onRetry: (() -> Void)? = nil,
        retryLabel: String = "다시 시도",
        retryEnabled: Bool = true,
        @ViewBuilder secondaryAction: () -> SecondaryAction
    ) {
        self.message = message
        self.title = title
        self.onRetry = onRetry
        self.retryLabel = retryLabel
        self.retryEnabled = retryEnabled
        self.secondaryLabel = nil
        self.onSecondary = nil
        self.secondaryView = AnyView(secondaryAction())
    }

    private var hasActions: Bool {
        onRetry != nil || secondaryView != nil || (secondaryLabel != nil && onSecondary != nil)
    }

    var body: some View {
        if hasActions {
            DsStatusBody(
                icon: .wifiOff,
                tint: DsColor.danger,
                background: DsColor.surface,
                title: title,
                message: message
            ) {
                VStack(spacing: 12) {
                    if let onRetry {
                        DsButton(retryLabel, enabled: retryEnabled) {
                            onRetry()
                        }
                        .frame(maxWidth: 200)
                    }
                    if let secondaryView {
                        secondaryView
                    } else if let secondaryLabel, let onSecondary {
                        DsButton(secondaryLabel, style: .ghost) {
                            onSecondary()
                        }
                        .frame(maxWidth: 200)
                    }
                }
            }
        } else {
            DsStatusBody(
                icon: .wifiOff,
                tint: DsColor.danger,
                background: DsColor.surface,
                title: title,
                message: message
            )
        }
    }
}
