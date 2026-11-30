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
        .frame(maxWidth: .infinity, minHeight: 56)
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
        .frame(maxWidth: .infinity, minHeight: 56)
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
