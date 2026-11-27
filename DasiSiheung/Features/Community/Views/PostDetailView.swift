import SwiftUI

private struct CommunityViewerSession: Identifiable {
    let id = UUID()
    let photos: [CommunityViewerPhoto]
    let startIndex: Int
}

private enum PostDetailSheet: Identifiable {
    case ownerMenu
    case reportMenu
    case comment(CommunityComment)

    var id: String {
        switch self {
        case .ownerMenu: return "owner"
        case .reportMenu: return "report"
        case .comment(let comment): return "comment-\(comment.id)"
        }
    }
}

/// COMM-02 게시글 상세 화면.
struct PostDetailView: View {
    @State private var viewModel: PostDetailViewModel
    private let onBack: () -> Void
    private let onEdit: (String) -> Void
    private let onDeleted: () -> Void
    private let onReport: (CommonReportTarget) -> Void

    @State private var inputText = ""
    @State private var editingCommentId: String?
    @State private var activeSheet: PostDetailSheet?
    @State private var showDeleteDialog = false
    @State private var viewerSession: CommunityViewerSession?
    @State private var toast = DsToastState()

    private static let commentMaxLength = 1000

    init(
        postId: String,
        service: any CommunityServiceProtocol = LiveCommunityService(),
        onBack: @escaping () -> Void,
        onEdit: @escaping (String) -> Void,
        onDeleted: @escaping () -> Void,
        onReport: @escaping (CommonReportTarget) -> Void
    ) {
        self._viewModel = State(initialValue: PostDetailViewModel(postId: postId, service: service))
        self.onBack = onBack
        self.onEdit = onEdit
        self.onDeleted = onDeleted
        self.onReport = onReport
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                Group {
                    switch viewModel.state {
                    case .pending:
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .skeleton:
                        detailSkeleton
                    case .failed:
                        DsErrorState(
                            message: "삭제된 글이거나 연결이 불안정해요.\n잠시 뒤 다시 시도해 주세요.",
                            title: "게시글을 불러오지 못했어요",
                            onRetry: { viewModel.reload() }
                        )
                        .padding(.horizontal, DsSpace.gutter)
                    case .loaded(let detail):
                        detailContent(detail)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if viewModel.state.dataOrNil != nil {
                    commentComposer
                }
            }
            .background(DsColor.bg.ignoresSafeArea())
            .dsToast(toast, bottomPadding: 84)
            .overlay {
                DsSubmittingOverlay(visible: viewModel.deleting)
            }

            if showDeleteDialog {
                DsDialog(
                    title: "게시글을 삭제할까요?",
                    message: "삭제한 글과 댓글은 되돌릴 수 없어요.",
                    confirmLabel: "삭제",
                    dismissLabel: "취소",
                    destructive: true,
                    onConfirm: {
                        showDeleteDialog = false
                        viewModel.delete(onDeleted: onDeleted)
                    },
                    onDismiss: {
                        showDeleteDialog = false
                    }
                )
            }
        }
        .navigationTitle("게시글")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let detail = viewModel.state.dataOrNil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        activeSheet = detail.post.mine ? .ownerMenu : .reportMenu
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("게시글 메뉴")
                }
            }
        }
        .onChange(of: viewModel.errorMessage) { _, newValue in
            guard let newValue else { return }
            toast.show(newValue, tone: .error)
            viewModel.consumeErrorMessage()
        }
        .sheet(item: $activeSheet) { sheet in
            DsBottomSheet {
                sheetBody(for: sheet)
            }
        }
        .fullScreenCover(item: $viewerSession) { session in
            CommunityPhotoViewer(photos: session.photos, startIndex: session.startIndex) {
                viewerSession = nil
            }
        }
    }

    private func detailContent(_ detail: CommunityPostDetail) -> some View {
        let post = detail.post
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    CommunityPostTag(post.subLabel)
                    if let regionLabel = post.regionLabel {
                        CommunityPostTag(regionLabel)
                    }
                }

                Text(post.title)
                    .dsTypography(DsType.title)
                    .foregroundStyle(DsColor.text)

                HStack(spacing: 10) {
                    CommunityInitialAvatar(name: post.author, size: 36, highlighted: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(post.author)
                            .dsTypography(DsType.bodyStrong)
                            .foregroundStyle(DsColor.text)
                        Text(post.postedAgo)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }
                }

                Text(post.body)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.text)

                ForEach(Array(post.photos.enumerated()), id: \.element.id) { index, photo in
                    Button {
                        viewerSession = CommunityViewerSession(
                            photos: post.photos.map { .remote($0.url) },
                            startIndex: index
                        )
                    } label: {
                        DsImage(
                            url: photo.url,
                            contentDescription: "게시글 사진 \(index + 1)/\(post.photos.count)",
                            cornerRadius: DsRadius.card
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
                }

                Rectangle()
                    .fill(DsColor.surface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 8)
                    .accessibilityHidden(true)

                Text("댓글 \(post.commentCount)")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)

                if detail.comments.isEmpty && !detail.hasMoreComments {
                    Text("아직 댓글이 없어요. 문의가 오면 여기에 보여요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }

                ForEach(detail.comments) { comment in
                    commentRow(comment)
                }

                if detail.hasMoreComments {
                    VStack(alignment: .leading, spacing: 8) {
                        switch viewModel.commentPageLoad {
                        case .loading:
                            Text("다음 댓글을 불러오는 중…")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        case .failed:
                            Text("다음 댓글을 불러오지 못했어요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            DsButton("다시 시도", style: .secondary) {
                                viewModel.loadMoreComments()
                            }
                        case .idle:
                            DsButton("댓글 더 보기", style: .secondary) {
                                viewModel.loadMoreComments()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
    }

    private func commentRow(_ comment: CommunityComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CommunityInitialAvatar(name: comment.author, size: 32, highlighted: false)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author)
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.text)
                    if comment.byPostAuthor {
                        CommunityPostTag("작성자")
                    }
                }
                Text(comment.text)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.text)
                if comment.edited {
                    Text("(수정됨)")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(comment.mine ? 10 : 0)
        .background(
            comment.mine ? DsColor.pointTint : Color.clear,
            in: RoundedRectangle(cornerRadius: DsRadius.sm)
        )
        .contentShape(Rectangle())
        .onLongPressGesture {
            activeSheet = .comment(comment)
        }
        .accessibilityAction(named: comment.mine ? "댓글 수정" : "댓글 신고") {
            activeSheet = .comment(comment)
        }
    }

    private var commentComposer: some View {
        let isEditing = editingCommentId != nil
        let isTrimmedEmpty = inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sendEnabled = !isTrimmedEmpty && !viewModel.sending

        return VStack(spacing: 0) {
            DsDivider()
            if isEditing {
                HStack {
                    Text("댓글 수정 중")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.text)
                    Spacer()
                    Button("취소") {
                        editingCommentId = nil
                        inputText = ""
                    }
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.textSub)
                    .padding(4)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 8)
                .background(DsColor.pointTint)
            }

            HStack(alignment: .center, spacing: 8) {
                TextField(
                    "",
                    text: $inputText,
                    prompt: Text(isEditing ? "수정할 내용을 입력해 주세요" : "댓글을 입력해 주세요")
                        .font(DsType.body.font)
                        .foregroundColor(DsColor.textSub),
                    axis: .vertical
                )
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
                .tint(DsColor.pointText)
                .lineLimit(1...4)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 22))
                .accessibilityLabel("댓글 입력")
                .onChange(of: inputText) { _, newValue in
                    if newValue.count > Self.commentMaxLength {
                        inputText = String(newValue.prefix(Self.commentMaxLength))
                    }
                }

                Button {
                    submitComment()
                } label: {
                    DsIcon(.send, size: 20, color: DsColor.onPoint)
                        .frame(width: 48, height: 48)
                        .background(DsColor.point.opacity(sendEnabled ? 1 : 0.4), in: Circle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                .disabled(!sendEnabled)
                .accessibilityLabel(isEditing ? "댓글 수정 완료" : "댓글 등록")
            }
            .padding(.leading, DsSpace.gutter)
            .padding(.trailing, 8)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .background(DsColor.bg)
    }

    private func submitComment() {
        if let targetId = editingCommentId {
            viewModel.editComment(commentId: targetId, text: inputText) {
                inputText = ""
                editingCommentId = nil
            }
        } else {
            viewModel.sendComment(inputText) {
                inputText = ""
            }
        }
    }

    private var detailSkeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DsSkeleton(.box)
                    .frame(width: 120, height: 22)
                DsSkeleton(.line)
                    .frame(height: 24)
                HStack(spacing: 10) {
                    DsSkeleton(.circle)
                        .frame(width: 36, height: 36)
                    DsSkeleton(.line)
                        .frame(width: 80, height: 14)
                }
                DsSkeleton(.line)
                    .frame(height: 14)
                DsSkeleton(.line)
                    .frame(width: 220, height: 14)
                DsSkeleton(.box)
                    .frame(height: 180)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)
            .accessibilityLabel("불러오는 중")
        }
    }

    @ViewBuilder
    private func sheetBody(for sheet: PostDetailSheet) -> some View {
        VStack(spacing: 0) {
            switch sheet {
            case .ownerMenu:
                sheetRow(icon: .edit, label: "수정하기", color: DsColor.text) {
                    activeSheet = nil
                    if let postId = viewModel.state.dataOrNil?.post.id {
                        onEdit(postId)
                    }
                }
                sheetRow(icon: .trash, label: "삭제하기", color: DsColor.danger) {
                    activeSheet = nil
                    showDeleteDialog = true
                }
            case .reportMenu:
                sheetRow(icon: .flag, label: "신고하기", color: DsColor.danger) {
                    activeSheet = nil
                    if let post = viewModel.state.dataOrNil?.post {
                        onReport(CommonReportTarget(kind: "post", id: post.id, title: post.title))
                    }
                }
            case .comment(let comment):
                if comment.mine {
                    sheetRow(icon: .edit, label: "수정하기", color: DsColor.text) {
                        activeSheet = nil
                        editingCommentId = comment.id
                        inputText = comment.text
                    }
                } else {
                    sheetRow(icon: .flag, label: "신고하기", color: DsColor.danger) {
                        activeSheet = nil
                        let previewTitle = String(comment.text.prefix(40))
                        onReport(CommonReportTarget(kind: "comment", id: comment.id, title: previewTitle))
                    }
                }
            }

            Spacer().frame(height: 8)
            DsButton("닫기", style: .secondary) {
                activeSheet = nil
            }
        }
    }

    private func sheetRow(icon: DsIconName, label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                DsIcon(icon, size: 22, color: color)
                Text(label)
                    .dsTypography(DsType.bodyStrong)
                    .foregroundStyle(color)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
    }
}
