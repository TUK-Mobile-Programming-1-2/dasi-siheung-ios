import Observation
import SwiftUI

/// 토스트 톤. `.success`는 포인트 체크, `.error`는 위험 아이콘을 붙인다.
enum DsToastTone: Equatable, Sendable {
    case success
    case error
}

/// 토스트 상태. `show()` 하면 1.5초 뒤 자동으로 닫힌다.
@MainActor
@Observable
final class DsToastState {
    private(set) var message: String?
    private(set) var tone: DsToastTone = .success
    private(set) var serial: Int = 0

    init(initialMessage: String? = nil, tone: DsToastTone = .success) {
        if let initialMessage {
            show(initialMessage, tone: tone)
        }
    }

    func show(_ text: String, tone: DsToastTone = .success) {
        message = text
        self.tone = tone
        serial += 1
    }

    func clear() {
        message = nil
    }
}

/// 화면 아래 토스트 카드. 배경 `DsColor.toastBg`, 테두리 `DsColor.toastLine`, 그림자 검정 12%(y 6, radius 20).
struct DsToastView: View {
    let message: String
    let tone: DsToastTone

    init(message: String, tone: DsToastTone = .success) {
        self.message = message
        self.tone = tone
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        HStack(spacing: 10) {
            if tone == .error {
                DsIcon(.info, size: 18, color: DsColor.danger)
            } else {
                DsIcon(.check, size: 18, color: DsColor.point)
            }
            Text(message)
                .dsTypography(DsType.bodyStrong)
                .foregroundStyle(DsColor.toastText)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(DsColor.toastBg, in: shape)
        .overlay(
            shape.strokeBorder(DsColor.toastLine, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 20, x: 0, y: 6)
        .accessibilityElement(children: .combine)
    }
}

/// 화면 하단에 토스트를 띄우고 1.5초 뒤 자동으로 숨긴다.
struct DsToastHost: View {
    private struct AnimationKey: Equatable {
        let serial: Int
        let isVisible: Bool
    }

    let state: DsToastState
    let bottomPadding: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: DsToastState, bottomPadding: CGFloat = 16) {
        self.state = state
        self.bottomPadding = bottomPadding
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let message = state.message {
                DsToastView(message: message, tone: state.tone)
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.bottom, bottomPadding)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .bottom).combined(with: .opacity)
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
        .animation(
            reduceMotion ? .linear(duration: 0.15) : .easeInOut(duration: 0.22),
            value: AnimationKey(serial: state.serial, isVisible: state.message != nil)
        )
        .task(id: state.serial) {
            guard state.message != nil else { return }
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            state.clear()
        }
    }
}

extension View {
    func dsToast(_ state: DsToastState?, bottomPadding: CGFloat = 16) -> some View {
        overlay(alignment: .bottom) {
            if let state {
                DsToastHost(state: state, bottomPadding: bottomPadding)
            }
        }
    }
}

/// 가운데 확인창. 뒤 스크림은 `DsColor.scrim`, 스크림을 누르면 닫힌다.
struct DsDialog<ExtraContent: View>: View {
    let title: String
    let message: String
    let confirmLabel: String
    let confirmTypography: DsTextStyle?
    let dismissLabel: String?
    let destructive: Bool
    let confirmEnabled: Bool
    let onConfirm: () -> Void
    let onDismiss: () -> Void
    let content: ExtraContent

    init(
        title: String,
        message: String,
        confirmLabel: String,
        confirmTypography: DsTextStyle? = nil,
        dismissLabel: String? = "취소",
        destructive: Bool = false,
        confirmEnabled: Bool = true,
        onConfirm: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> ExtraContent
    ) {
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.confirmTypography = confirmTypography
        self.dismissLabel = dismissLabel
        self.destructive = destructive
        self.confirmEnabled = confirmEnabled
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self.content = content()
    }

    var body: some View {
        ZStack {
            DsColor.scrim
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .dsTypography(DsType.titleL)
                    .foregroundStyle(DsColor.text)
                Spacer().frame(height: 8)
                Text(message)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
                if ExtraContent.self != EmptyView.self {
                    Spacer().frame(height: 16)
                    content
                }
                Spacer().frame(height: 24)
                HStack(spacing: 8) {
                    if let dismissLabel {
                        DsButton(dismissLabel, style: .secondary) {
                            onDismiss()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    DsButton(
                        confirmLabel,
                        enabled: confirmEnabled,
                        destructive: destructive,
                        labelTypography: confirmTypography
                    ) {
                        onConfirm()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.card))
            .padding(.horizontal, 24)
            .accessibilityAddTraits(.isModal)
        }
    }
}

extension DsDialog where ExtraContent == EmptyView {
    init(
        title: String,
        message: String,
        confirmLabel: String,
        confirmTypography: DsTextStyle? = nil,
        dismissLabel: String? = "취소",
        destructive: Bool = false,
        confirmEnabled: Bool = true,
        onConfirm: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.init(
            title: title,
            message: message,
            confirmLabel: confirmLabel,
            confirmTypography: confirmTypography,
            dismissLabel: dismissLabel,
            destructive: destructive,
            confirmEnabled: confirmEnabled,
            onConfirm: onConfirm,
            onDismiss: onDismiss
        ) {
            EmptyView()
        }
    }
}

/// 하단 시트 안 단일 선택 행(선택 시 `pointTint` 배경 + `pointText` + 체크 아이콘).
struct DsSheetOption: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    init(_ label: String, selected: Bool, action: @escaping () -> Void) {
        self.label = label
        self.selected = selected
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        Button(action: action) {
            HStack(spacing: 12) {
                Text(label)
                    .dsTypography(selected ? DsType.heading : DsType.body)
                    .foregroundStyle(selected ? DsColor.pointText : DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    DsIcon(.check, size: 20, color: DsColor.pointText)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(selected ? DsColor.pointTint : Color.clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(DsPressButtonStyle())
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct DsSheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// 하단 시트 공통 컨테이너. `surfaceRaised` 배경, 선택적 `titleL` 제목, 본문 크기에 맞춘 동적 높이 디텐트를 제공한다.
struct DsBottomSheet<Content: View>: View {
    let title: String?
    let detents: Set<PresentationDetent>?
    let content: Content

    @State private var measuredHeight: CGFloat = 0

    init(
        title: String? = nil,
        detents: Set<PresentationDetent>? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.detents = detents
        self.content = content()
    }

    var body: some View {
        let fitted = measuredHeight > 0
            ? Set<PresentationDetent>([.height(max(measuredHeight, 160)), .large])
            : Set<PresentationDetent>([.medium, .large])
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .dsTypography(DsType.titleL)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 16)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DsSpace.gutter)
        .padding(.top, 20)
        .padding(.bottom, 24)
        .background {
            GeometryReader { proxy in
                Color.clear.preference(key: DsSheetHeightKey.self, value: proxy.size.height)
            }
        }
        .onPreferenceChange(DsSheetHeightKey.self) { height in
            if height > 0 { measuredHeight = height }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(DsColor.surfaceRaised.ignoresSafeArea())
        .presentationDetents(detents ?? fitted)
        .presentationDragIndicator(.visible)
        .presentationBackground(DsColor.surfaceRaised)
    }
}

/// 제출 중일 때만 쓰는 전체 화면 스피너 오버레이.
struct DsSubmittingOverlay: View {
    let visible: Bool

    init(visible: Bool) {
        self.visible = visible
    }

    var body: some View {
        if visible {
            ZStack {
                DsColor.scrim
                    .opacity(0.4)
                    .ignoresSafeArea()
                DsSpinner(size: 32, color: DsColor.point, lineWidth: 3)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("처리 중")
            .accessibilityAddTraits(.isModal)
        }
    }
}
