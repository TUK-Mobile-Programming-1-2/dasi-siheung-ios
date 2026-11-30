import SwiftUI

// MARK: - BlockedUsersView

struct BlockedUsersView: View {
    private let onBack: () -> Void
    @State private var viewModel: BlockedUsersViewModel

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void
    ) {
        self.onBack = onBack
        _viewModel = State(initialValue: BlockedUsersViewModel(service: service))
    }

    var body: some View {
        let isEmptyLoaded: Bool = {
            if case .loaded(let list) = viewModel.state { return list.isEmpty }
            return false
        }()
        let isFailed = viewModel.state.isFailed
        let useUnscrolled = isEmptyLoaded || isFailed

        DsSubScreen(title: "차단한 사용자", onBack: onBack, scroll: !useUnscrolled) {
            if isEmptyLoaded {
                DsStatusBody(
                    icon: .block,
                    tint: DsColor.textSub,
                    background: DsColor.surface,
                    title: "차단한 사용자가 없어요",
                    message: "채팅이나 게시글에서 차단하면 여기에 보여요.\n차단을 풀면 다시 메시지를 받을 수 있어요."
                )
            } else {
                CommonLoadContent(
                    state: viewModel.state,
                    failedTitle: "차단한 사용자를 불러오지 못했어요",
                    onRetry: { viewModel.retry() }
                ) { users in
                    VStack(spacing: 0) {
                        ForEach(users) { user in
                            DsListRow(
                                user.nickname,
                                subtitle: user.blockedAt.isEmpty ? "차단됨" : "\(user.blockedAt) 차단"
                            ) {
                                Button {
                                    Task { await viewModel.unblock(memberId: user.memberId) }
                                } label: {
                                    Text("차단 해제")
                                        .dsTypography(DsType.labelBold)
                                        .foregroundStyle(DsColor.text)
                                        .frame(width: 96, height: 40)
                                        .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: DsRadius.sm)
                                                .strokeBorder(DsColor.line, lineWidth: 1)
                                        }
                                }
                                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
                                .disabled(viewModel.busy)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: isFailed ? .infinity : nil)
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - NoticesView & NoticeDetailView

struct NoticesView: View {
    private let onBack: () -> Void
    private let onOpen: (String) -> Void
    @State private var viewModel: NoticesViewModel

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void,
        onOpen: @escaping (String) -> Void
    ) {
        self.onBack = onBack
        self.onOpen = onOpen
        _viewModel = State(initialValue: NoticesViewModel(service: service))
    }

    var body: some View {
        DsSubScreen(title: "공지사항", onBack: onBack) {
            Spacer().frame(height: 8)
            CommonLoadContent(
                state: viewModel.state,
                failedTitle: "공지사항을 불러오지 못했어요",
                onRetry: { viewModel.retry() }
            ) { list in
                if list.isEmpty {
                    Text("등록된 공지가 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                        .padding(.vertical, 24)
                } else {
                    VStack(spacing: 0) {
                        ForEach(list) { notice in
                            Button {
                                onOpen(notice.id)
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        DsBadge(notice.tag)
                                        Text(notice.title)
                                            .dsTypography(DsType.bodyStrong)
                                            .foregroundStyle(DsColor.text)
                                            .multilineTextAlignment(.leading)
                                        Text(notice.date)
                                            .dsTypography(DsType.caption)
                                            .foregroundStyle(DsColor.textSub)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    DsIcon(.chevronRight, size: 20, color: DsColor.textSub)
                                }
                                .padding(.vertical, 16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
                            DsDivider()
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

struct NoticeDetailView: View {
    private let noticeId: String
    private let onBack: () -> Void
    @State private var viewModel: NoticeDetailViewModel

    init(
        noticeId: String,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void
    ) {
        self.noticeId = noticeId
        self.onBack = onBack
        _viewModel = State(initialValue: NoticeDetailViewModel(noticeId: noticeId, service: service))
    }

    var body: some View {
        DsSubScreen(title: "공지사항", onBack: onBack) {
            Spacer().frame(height: 16)
            CommonLoadContent(
                state: viewModel.state,
                failedTitle: "공지를 불러오지 못했어요",
                onRetry: { viewModel.retry() }
            ) { notice in
                if let notice, notice.id == noticeId {
                    DsBadge(notice.tag)
                    Spacer().frame(height: 8)
                    Text(notice.title)
                        .dsTypography(DsType.titleL)
                        .foregroundStyle(DsColor.text)
                    Spacer().frame(height: 12)
                    Text(notice.date)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    Spacer().frame(height: 12)
                    DsDivider()
                    Spacer().frame(height: 16)
                    ForEach(Array(notice.body.enumerated()), id: \.offset) { _, paragraph in
                        Text(paragraph)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.text)
                        Spacer().frame(height: 12)
                    }
                } else {
                    Text("삭제되었거나 없는 공지예요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - FaqView

struct FaqView: View {
    private let onBack: () -> Void
    @State private var viewModel: FaqViewModel
    @State private var expandedIndex: Int = 0

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void
    ) {
        self.onBack = onBack
        _viewModel = State(initialValue: FaqViewModel(service: service))
    }

    var body: some View {
        DsSubScreen(title: "자주 묻는 질문", onBack: onBack) {
            Spacer().frame(height: 8)
            CommonLoadContent(
                state: viewModel.state,
                failedTitle: "자주 묻는 질문을 불러오지 못했어요",
                onRetry: { viewModel.reload() }
            ) { faqs in
                if faqs.isEmpty {
                    Text(FaqViewModel.preparingMessage)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                        .padding(.vertical, 24)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(faqs.enumerated()), id: \.offset) { index, faq in
                            let isOpen = expandedIndex == index
                            Button {
                                expandedIndex = isOpen ? -1 : index
                            } label: {
                                HStack(spacing: 12) {
                                    Text("Q. \(faq.question)")
                                        .dsTypography(DsType.bodyStrong)
                                        .foregroundStyle(DsColor.text)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    DsIcon(isOpen ? .minus : .plus, size: 20, color: DsColor.textSub)
                                }
                                .padding(.vertical, 16)
                                .frame(minHeight: 54)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
                            .accessibilityValue(isOpen ? "펼쳐짐" : "접힘")

                            if isOpen {
                                DsInfoBox(cornerRadius: DsRadius.sm) {
                                    Text(faq.answer)
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(DsColor.textSub)
                                }
                                Spacer().frame(height: 16)
                            }
                            DsDivider()
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - MyReportsView & MyReportDetailView

struct MyReportsView: View {
    private let onBack: () -> Void
    private let onOpenDetail: (String) -> Void
    @State private var viewModel: MyReportsViewModel

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void,
        onOpenDetail: @escaping (String) -> Void = { _ in }
    ) {
        self.onBack = onBack
        self.onOpenDetail = onOpenDetail
        _viewModel = State(initialValue: MyReportsViewModel(service: service))
    }

    var body: some View {
        DsSubScreen(title: "내 신고 내역", onBack: onBack) {
            Spacer().frame(height: 16)
            CommonLoadContent(
                state: viewModel.state,
                failedTitle: "신고 내역을 불러오지 못했어요",
                onRetry: { viewModel.reload() }
            ) { reports in
                if reports.isEmpty {
                    Text("신고한 내역이 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                } else {
                    VStack(spacing: 12) {
                        ForEach(reports) { report in
                            Button {
                                onOpenDetail(report.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("\(report.date) 신고")
                                            .dsTypography(DsType.caption)
                                            .foregroundStyle(DsColor.textSub)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        if !report.status.label.isEmpty {
                                            DsBadge(report.status.label)
                                        }
                                    }
                                    Text(report.title)
                                        .dsTypography(DsType.headingL)
                                        .foregroundStyle(DsColor.text)
                                        .multilineTextAlignment(.leading)
                                    Text(report.result)
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(DsColor.textSub)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.card))
                                .overlay {
                                    RoundedRectangle(cornerRadius: DsRadius.card)
                                        .strokeBorder(DsColor.line, lineWidth: 1)
                                }
                            }
                            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
                        }
                    }
                    Spacer().frame(height: 24)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

struct MyReportDetailView: View {
    private let onBack: () -> Void
    @State private var viewModel: MyReportDetailViewModel

    init(
        reportId: String,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void
    ) {
        self.onBack = onBack
        _viewModel = State(initialValue: MyReportDetailViewModel(reportId: reportId, service: service))
    }

    var body: some View {
        DsSubScreen(title: "신고 상세", onBack: onBack) {
            Spacer().frame(height: 16)
            CommonLoadContent(
                state: viewModel.state,
                failedTitle: "신고 상세를 불러오지 못했어요",
                onRetry: { viewModel.reload() }
            ) { report in
                if let report {
                    HStack {
                        Text(report.reportedAt.isEmpty ? "\(report.date) 접수" : report.reportedAt)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !report.status.label.isEmpty {
                            DsBadge(report.status.label)
                        }
                    }
                    Spacer().frame(height: 8)
                    Text(report.title)
                        .dsTypography(DsType.title)
                        .foregroundStyle(DsColor.text)
                    Spacer().frame(height: 16)

                    VStack(alignment: .leading, spacing: 16) {
                        if !report.targetKind.isEmpty || !report.targetTitle.isEmpty {
                            let targetText = [report.targetKind, report.targetTitle]
                                .filter { !$0.isEmpty }
                                .joined(separator: " · ")
                            reportInfoRow(label: "신고 대상", value: targetText)
                        }
                        if !report.reason.isEmpty {
                            reportInfoRow(label: "신고 사유", value: report.reason)
                        }
                        reportInfoRow(
                            label: "자세한 내용",
                            value: report.detail.isEmpty ? "작성한 내용이 없어요." : report.detail
                        )
                        reportInfoRow(label: "신고 번호", value: report.id)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

                    if !report.result.isEmpty {
                        Spacer().frame(height: 24)
                        Text("처리 상태")
                            .dsTypography(DsType.headingL)
                            .foregroundStyle(DsColor.text)
                        Spacer().frame(height: 6)
                        Text(report.result)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                    }
                    Spacer().frame(height: 24)
                } else {
                    Text("신고 내역을 찾을 수 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }

    private func reportInfoRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(value)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - LicensesView & LicenseDetailView

enum LicenseKind: String, Hashable, Identifiable {
    case apache
    case appleSdk

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apache: return "Apache License 2.0"
        case .appleSdk: return "Apple SDK 라이선스 안내"
        }
    }

    var intro: String {
        switch self {
        case .apache:
            return "Swift 표준 라이브러리 및 관련 오픈소스 런타임은 Apache License 2.0에 따라 제공돼요.\n출처와 라이선스 고지를 함께 표시해요."
        case .appleSdk:
            return "다시, 시흥 iOS 앱은 Apple의 공식 시스템 프레임워크를 사용해 동작해요.\n해당 SDK는 Apple Developer 이용약관에 따라 사용해요."
        }
    }

    var linkLabel: String {
        switch self {
        case .apache: return "swift.org/LICENSE.txt"
        case .appleSdk: return "developer.apple.com/terms"
        }
    }

    var url: URL? {
        switch self {
        case .apache: return URL(string: "https://swift.org/LICENSE.txt")
        case .appleSdk: return URL(string: "https://developer.apple.com/terms/")
        }
    }
}

private struct OpenSourceLibraryItem: Identifiable {
    let name: String
    let license: LicenseKind
    var id: String { name }
}

private let openSourceLibraries: [OpenSourceLibraryItem] = [
    OpenSourceLibraryItem(name: "Swift Standard Library", license: .apache),
    OpenSourceLibraryItem(name: "SwiftUI · Observation", license: .appleSdk),
    OpenSourceLibraryItem(name: "MapKit · CoreLocation", license: .appleSdk),
    OpenSourceLibraryItem(name: "PhotosUI · UIKit", license: .appleSdk),
    OpenSourceLibraryItem(name: "Foundation · Security", license: .appleSdk),
]

struct LicensesView: View {
    private let onBack: () -> Void
    @State private var selectedLicense: LicenseKind?

    init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    var body: some View {
        DsSubScreen(title: "오픈소스 라이선스", onBack: onBack) {
            Spacer().frame(height: 8)
            ForEach(Array(openSourceLibraries.enumerated()), id: \.element.id) { index, item in
                DsListRow(
                    item.name,
                    subtitle: item.license.title,
                    divider: index < openSourceLibraries.count - 1,
                    onClick: {
                        selectedLicense = item.license
                    }
                )
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .navigationDestination(item: $selectedLicense) { kind in
            LicenseDetailView(kind: kind) {
                selectedLicense = nil
            }
        }
    }
}

struct LicenseDetailView: View {
    private let kind: LicenseKind
    private let onBack: () -> Void
    @Environment(\.openURL) private var openURL

    init(kind: LicenseKind, onBack: @escaping () -> Void) {
        self.kind = kind
        self.onBack = onBack
    }

    var body: some View {
        DsSubScreen(title: kind.title, onBack: onBack) {
            Spacer().frame(height: 16)
            Text(kind.intro)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 16)

            Button {
                if let url = kind.url {
                    openURL(url)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("전문 보기")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    Text(kind.linkLabel)
                        .dsTypography(DsType.bodyBold)
                        .foregroundStyle(DsColor.pointText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            .accessibilityLabel("전문 보기, \(kind.linkLabel)")
        }
        .toolbar(.hidden, for: .tabBar)
    }
}
