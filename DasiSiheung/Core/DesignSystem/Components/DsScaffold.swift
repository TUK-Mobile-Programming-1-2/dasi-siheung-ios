import SwiftUI

private struct AccessibilityHeaderModifier: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.accessibilityAddTraits(.isHeader)
        } else {
            content
        }
    }
}

/// 상단 바(뒤로 화살표 + 제목 + 오른쪽 액션). 높이 56pt.
struct DsTopBar<Actions: View>: View {
    let title: String
    let onBack: (() -> Void)?
    let headingTitle: Bool
    let actions: Actions

    init(
        title: String,
        onBack: (() -> Void)?,
        headingTitle: Bool = false,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.onBack = onBack
        self.headingTitle = headingTitle
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 4) {
            if let onBack {
                DsIconButton(.back, accessibilityLabel: "뒤로") {
                    onBack()
                }
            }
            Text(title)
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(AccessibilityHeaderModifier(enabled: headingTitle))
            if Actions.self != EmptyView.self {
                actions
            }
        }
        .padding(.leading, onBack == nil ? DsSpace.gutter : 4)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
    }
}

extension DsTopBar where Actions == EmptyView {
    init(title: String, onBack: (() -> Void)?, headingTitle: Bool = false) {
        self.init(title: title, onBack: onBack, headingTitle: headingTitle) {
            EmptyView()
        }
    }
}

/// 홈·내 활동 등 탭 루트 상단 바(제목 + 알림 벨 버튼). 높이 56pt.
struct DsTopBarHome: View {
    let title: String
    let onNotifications: () -> Void

    init(title: String, onNotifications: @escaping () -> Void) {
        self.title = title
        self.onNotifications = onNotifications
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .dsTypography(DsType.title)
                .foregroundStyle(DsColor.text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            DsIconButton(.bell, accessibilityLabel: "알림") {
                onNotifications()
            }
        }
        .padding(.leading, DsSpace.gutter)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
    }
}

/// 탭 루트 화면 머리(마이·채팅). Display 제목 + 오른쪽 액션 버튼.
struct DsTabHeader<Actions: View>: View {
    let title: String
    let actions: Actions

    init(_ title: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.actions = actions()
    }

    init(title: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if Actions.self != EmptyView.self {
                actions
            }
        }
        .padding(.leading, DsSpace.gutter)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 54)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
    }
}

extension DsTabHeader where Actions == EmptyView {
    init(_ title: String) {
        self.init(title) {
            EmptyView()
        }
    }

    init(title: String) {
        self.init(title: title) {
            EmptyView()
        }
    }
}

/// 탭바 없는 하위 화면 틀: 네이티브 네비게이션 바 + 선택적 스크롤 본문 + 하단 고정 CTA + 토스트.
struct DsSubScreen<Actions: View, BottomBar: View, Content: View>: View {
    let title: String
    let onBack: (() -> Void)?
    let interceptBack: Bool
    let toast: DsToastState?
    let scroll: Bool
    let actions: Actions
    let bottomBar: BottomBar
    let content: Content

    init(
        title: String,
        onBack: (() -> Void)? = nil,
        interceptBack: Bool = false,
        toast: DsToastState? = nil,
        scroll: Bool = true,
        @ViewBuilder actions: () -> Actions,
        @ViewBuilder bottomBar: () -> BottomBar,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.onBack = onBack
        self.interceptBack = interceptBack
        self.toast = toast
        self.scroll = scroll
        self.actions = actions()
        self.bottomBar = bottomBar()
        self.content = content()
    }

    private var hasBottomBar: Bool {
        BottomBar.self != EmptyView.self
    }

    private var usesCustomBackButton: Bool {
        interceptBack && onBack != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if scroll {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DsSpace.gutter)
                }
                .dsScrollEdgeEffect(.all)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    content
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, DsSpace.gutter)
            }

            if hasBottomBar {
                DsBottomCta {
                    bottomBar
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(usesCustomBackButton)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if usesCustomBackButton, let onBack {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) {
                        Image(systemName: "chevron.backward")
                    }
                    .accessibilityLabel("뒤로")
                }
            }
            if Actions.self != EmptyView.self {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    actions
                }
            }
        }
        .dsToast(toast, bottomPadding: hasBottomBar ? 100 : 24)
    }
}

extension DsSubScreen where Actions == EmptyView {
    init(
        title: String,
        onBack: (() -> Void)? = nil,
        interceptBack: Bool = false,
        toast: DsToastState? = nil,
        scroll: Bool = true,
        @ViewBuilder bottomBar: () -> BottomBar,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            onBack: onBack,
            interceptBack: interceptBack,
            toast: toast,
            scroll: scroll,
            actions: { EmptyView() },
            bottomBar: bottomBar,
            content: content
        )
    }
}

extension DsSubScreen where BottomBar == EmptyView {
    init(
        title: String,
        onBack: (() -> Void)? = nil,
        interceptBack: Bool = false,
        toast: DsToastState? = nil,
        scroll: Bool = true,
        @ViewBuilder actions: () -> Actions,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            onBack: onBack,
            interceptBack: interceptBack,
            toast: toast,
            scroll: scroll,
            actions: actions,
            bottomBar: { EmptyView() },
            content: content
        )
    }
}

extension DsSubScreen where Actions == EmptyView, BottomBar == EmptyView {
    init(
        title: String,
        onBack: (() -> Void)? = nil,
        interceptBack: Bool = false,
        toast: DsToastState? = nil,
        scroll: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            title: title,
            onBack: onBack,
            interceptBack: interceptBack,
            toast: toast,
            scroll: scroll,
            actions: { EmptyView() },
            bottomBar: { EmptyView() },
            content: content
        )
    }
}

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

/// 스켈레톤 모양.
enum DsSkeletonShape: Sendable {
    case line
    case box
    case circle
}

/// 1.2초 주기로 반짝이는 스켈레톤 자리표시. 동작 줄이기(Reduce Motion) 시 애니메이션을 멈춘다.
struct DsSkeleton: View {
    let shape: DsSkeletonShape

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    init(_ shape: DsSkeletonShape = .line) {
        self.shape = shape
    }

    init(shape: DsSkeletonShape) {
        self.shape = shape
    }

    var body: some View {
        Group {
            if shape == .circle {
                Circle()
                    .fill(DsColor.skeleton)
                    .overlay(shimmerLayer)
                    .clipShape(Circle())
            } else {
                let rect = RoundedRectangle(cornerRadius: shape == .line ? DsRadius.pill : DsRadius.sm)
                rect
                    .fill(DsColor.skeleton)
                    .overlay(shimmerLayer)
                    .clipShape(rect)
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            startAnimationIfNeeded()
        }
        .onChange(of: reduceMotion) { _, newValue in
            if newValue {
                withAnimation(.linear(duration: 0)) {
                    phase = 0
                }
            } else {
                startAnimationIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var shimmerLayer: some View {
        if !reduceMotion {
            GeometryReader { proxy in
                let width = proxy.size.width
                LinearGradient(
                    colors: [.clear, DsColor.skeletonShine, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: width)
                .offset(x: -width + phase * 2 * width)
            }
            .allowsHitTesting(false)
        }
    }

    private func startAnimationIfNeeded() {
        guard !reduceMotion else {
            phase = 0
            return
        }
        phase = 0
        withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
            phase = 1
        }
    }
}

/// 스켈레톤 목록 행(원형 아바타 + 2줄).
struct DsSkeletonListRow: View {
    let avatar: CGFloat

    init(avatar: CGFloat = 48) {
        self.avatar = avatar
    }

    var body: some View {
        HStack(spacing: 12) {
            DsSkeleton(.circle)
                .frame(width: avatar, height: avatar)
            VStack(alignment: .leading, spacing: 8) {
                skeletonLine(ratio: 0.6)
                skeletonLine(ratio: 0.9)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    private func skeletonLine(ratio: CGFloat) -> some View {
        Color.clear
            .frame(height: 12)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    DsSkeleton(.line)
                        .frame(width: proxy.size.width * ratio, height: 12)
                }
            }
    }
}

/// 검색 바: 뒤로(검색 닫기) + 회색 알약 입력란 + 지우기(×). 열리면 바로 포커스된다.
struct DsSearchBar: View {
    @Binding var text: String
    let placeholder: String
    let onSearch: () -> Void
    let onClose: () -> Void

    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        placeholder: String = "검색어를 입력해 주세요",
        onSearch: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self._text = text
        self.placeholder = placeholder
        self.onSearch = onSearch
        self.onClose = onClose
    }

    var body: some View {
        HStack(spacing: 0) {
            DsIconButton(.back, accessibilityLabel: "검색 닫기") {
                onClose()
            }

            HStack(spacing: 10) {
                DsIcon(.search, size: 20, color: DsColor.text)
                ZStack(alignment: .leading) {
                    if text.isEmpty {
                        Text(placeholder)
                            .dsTypography(DsType.label)
                            .foregroundStyle(DsColor.textSub)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $text)
                        .dsTypography(DsType.label)
                        .foregroundStyle(DsColor.text)
                        .tint(DsColor.point)
                        .submitLabel(.search)
                        .onSubmit(onSearch)
                        .focused($isFocused)
                        .accessibilityLabel("검색어 입력")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        DsIcon(.close, size: 18, color: DsColor.textSub)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .frame(height: 44)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 22))
        }
        .padding(.leading, 4)
        .padding(.trailing, DsSpace.gutter)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
        .onAppear {
            isFocused = true
        }
    }
}

/// 대화방 날짜 구분 글자.
struct DsChatDateDivider: View {
    let date: String

    init(_ date: String) {
        self.date = date
    }

    init(date: String) {
        self.date = date
    }

    var body: some View {
        Text(date)
            .dsTypography(DsType.caption)
            .foregroundStyle(DsColor.textSub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}

/// 채팅 말풍선. 내 메시지는 오른쪽 주황, 상대 메시지는 왼쪽 회색.
struct DsChatBubble: View {
    let mine: Bool
    let text: String
    let time: String
    let read: Bool
    let hideBlankTime: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        mine: Bool,
        text: String,
        time: String,
        read: Bool = false,
        hideBlankTime: Bool = false
    ) {
        self.mine = mine
        self.text = text
        self.time = time
        self.read = read
        self.hideBlankTime = hideBlankTime
    }

    private var showTime: Bool {
        !hideBlankTime || !time.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var bubbleShape: UnevenRoundedRectangle {
        if mine {
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 4,
                topTrailingRadius: 18
            )
        } else {
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 4,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
        }
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                    bubbleBody
                    metadata
                }
                .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            } else {
                HStack(alignment: .bottom, spacing: 6) {
                    if mine {
                        Spacer(minLength: 32)
                        metadata
                        bubbleBody
                    } else {
                        bubbleBody
                        metadata
                        Spacer(minLength: 32)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mine ? "내 메시지" : "상대 메시지"), \(text), \(time)\(read ? ", 읽음" : "")")
    }

    @ViewBuilder
    private var metadata: some View {
        if (mine && read) || showTime {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(spacing: 6))
                : AnyLayout(VStackLayout(alignment: mine ? .trailing : .leading, spacing: 0))
            layout {
                if mine && read {
                    Text("읽음")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.point)
                }
                if showTime {
                    Text(time)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .fixedSize()
        }
    }

    private var bubbleBody: some View {
        DsMaxWidthLayout(maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : 256) {
            Text(text)
                .dsTypography(DsType.body)
                .foregroundStyle(mine ? DsColor.onPoint : DsColor.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(mine ? DsColor.point : DsColor.surface, in: bubbleShape)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DsMaxWidthLayout: Layout {
    let maxWidth: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        return subview.sizeThatFits(clampedProposal(proposal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(at: bounds.origin, proposal: clampedProposal(proposal))
    }

    private func clampedProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let maxWidth else { return proposal }
        let width = proposal.width.map { min($0, maxWidth) } ?? maxWidth
        return ProposedViewSize(width: width, height: proposal.height)
    }
}

/// 대화방을 불러오는 중 자리표시(아래 정렬 3개 말풍선).
struct DsChatSkeleton: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HStack {
                DsSkeleton(.box)
                    .frame(maxWidth: 230, minHeight: 56, maxHeight: 56)
                Spacer(minLength: 0)
            }
            HStack {
                Spacer(minLength: 0)
                DsSkeleton(.box)
                    .frame(maxWidth: 180, minHeight: 44, maxHeight: 44)
            }
            HStack {
                DsSkeleton(.box)
                    .frame(maxWidth: 230, minHeight: 56, maxHeight: 56)
                Spacer(minLength: 0)
            }
        }
        .padding(DsSpace.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}

/// 대화방 상단 '이 공간에 대한 대화' 배너.
struct DsChatSpaceBanner: View {
    let title: String
    let thumbnailURL: URL?
    let onClick: (() -> Void)?

    init(title: String, thumbnailURL: URL? = nil, onClick: (() -> Void)? = nil) {
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.onClick = onClick
    }

    var body: some View {
        Group {
            if let onClick {
                Button(action: onClick) {
                    bannerContent
                }
                .buttonStyle(DsPressButtonStyle())
                .accessibilityHint("공간 상세 보기")
            } else {
                bannerContent
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 8)
    }

    private var bannerContent: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        return HStack(spacing: 12) {
            DsImage(url: thumbnailURL, cornerRadius: 8)
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text("이 공간에 대한 대화")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(title)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if onClick != nil {
                Text("공간 보기")
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.pointText)
                DsIcon(.chevronRight, size: 16, color: DsColor.textSub)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: shape)
        .contentShape(shape)
    }
}

/// 가격 제안 내역 한 줄 모델.
struct DsOfferRow: Identifiable, Equatable, Sendable {
    let fromMe: Bool
    let who: String
    let amount: String
    let message: String
    let at: String
    let accepted: Bool
    let rejected: Bool
    let rejectionMessage: String

    var id: String {
        "\(fromMe)-\(who)-\(amount)-\(at)-\(message)-\(accepted)-\(rejected)-\(rejectionMessage)"
    }

    init(
        fromMe: Bool,
        who: String,
        amount: String,
        message: String = "",
        at: String = "",
        accepted: Bool = false,
        rejected: Bool = false,
        rejectionMessage: String = ""
    ) {
        self.fromMe = fromMe
        self.who = who
        self.amount = amount
        self.message = message
        self.at = at
        self.accepted = accepted
        self.rejected = rejected
        self.rejectionMessage = rejectionMessage
    }
}

/// 가격 제안 내역 목록(비어 있으면 그리지 않는다).
struct DsOfferHistory: View {
    let rows: [DsOfferRow]

    init(rows: [DsOfferRow]) {
        self.rows = rows
    }

    init(_ rows: [DsOfferRow]) {
        self.rows = rows
    }

    var body: some View {
        if !rows.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(row.who)
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.text)
                            if row.accepted {
                                DsBadge("합의", color: DsColor.pointText)
                            }
                            if row.rejected {
                                DsBadge("거절", color: DsColor.danger)
                            }
                            Text(row.at)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(row.amount)
                                .dsTypography(DsType.bodyBold)
                                .foregroundStyle(DsColor.text)
                                .fixedSize()
                        }

                        if !row.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(row.message)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        if !row.rejectionMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("거절 사유: \(row.rejectionMessage)")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.danger)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        row.fromMe ? DsColor.pointTint : DsColor.surface,
                        in: RoundedRectangle(cornerRadius: DsRadius.sm)
                    )
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// 원화 금액 표기 포맷터 (예: `"85000"` → `"85,000원"`).
enum DsWonFormatter {
    static func format(_ rawDigits: String) -> String {
        let digits = rawDigits.filter { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty else { return "" }
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        let normalized = trimmed.isEmpty ? "0" : trimmed
        var grouped = ""
        grouped.reserveCapacity(normalized.count + normalized.count / 3 + 1)
        for (index, ch) in normalized.enumerated() {
            if index > 0 && (normalized.count - index) % 3 == 0 {
                grouped.append(",")
            }
            grouped.append(ch)
        }
        return grouped + "원"
    }
}
