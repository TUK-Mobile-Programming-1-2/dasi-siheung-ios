import PhotosUI
import SwiftUI
import UIKit

private struct WriteViewerSession: Identifiable {
    let id = UUID()
    let photos: [CommunityViewerPhoto]
    let startIndex: Int
}

/// COMM-03 글쓰기 · 수정 화면.
struct PostWriteView: View {
    @State private var viewModel: PostWriteViewModel
    private let onBack: () -> Void
    private let onPosted: (String) -> Void
    private let onViewSavedPost: (String) -> Void

    @State private var selectedPickerItems: [PhotosPickerItem] = []
    @State private var showLeaveDialog = false
    @State private var copiedUnconfirmedDraft = false
    @State private var viewerSession: WriteViewerSession?

    init(
        startCategory: CommunityPostCategory? = nil,
        editingId: String? = nil,
        service: any CommunityServiceProtocol = LiveCommunityService(),
        onBack: @escaping () -> Void,
        onPosted: @escaping (String) -> Void,
        onViewSavedPost: ((String) -> Void)? = nil
    ) {
        self._viewModel = State(
            initialValue: PostWriteViewModel(
                startCategory: startCategory,
                editingId: editingId,
                service: service
            )
        )
        self.onBack = onBack
        self.onPosted = onPosted
        self.onViewSavedPost = onViewSavedPost ?? onPosted
    }

    var body: some View {
        Group {
            if viewModel.editLoadFailed {
                DsStatusScreen(
                    topTitle: "게시글 수정",
                    icon: .wifiOff,
                    tone: .negative,
                    title: "게시글을 불러오지 못했어요",
                    message: "연결을 확인하고 다시 시도해 주세요.",
                    primaryLabel: "다시 시도",
                    onPrimary: { viewModel.retryEditLoad() },
                    onBack: onBack
                )
            } else if viewModel.phase == .creationUnconfirmed {
                DsStatusScreen(
                    topTitle: "게시글 등록",
                    icon: .wifiOff,
                    tone: .neutral,
                    title: "등록 결과를 확인하지 못했어요",
                    message: "동네생활 목록에서 글이 올라갔는지 확인해 주세요. 나가기 전에 작성한 내용을 복사할 수 있어요.",
                    primaryLabel: "동네생활 목록 보기",
                    onPrimary: onBack,
                    onBack: onBack,
                    secondaryLabel: copiedUnconfirmedDraft ? "작성 내용 복사됨" : "작성 내용 복사",
                    onSecondary: {
                        UIPasteboard.general.string = "\(viewModel.draft.title)\n\n\(viewModel.draft.body)"
                        copiedUnconfirmedDraft = true
                    }
                )
            } else if viewModel.phase == .failed {
                let savedID = viewModel.savedPostID
                let failedTitle = savedID != nil
                    ? "본문은 저장됐어요"
                    : (viewModel.isEdit ? "게시글을 고치지 못했어요" : "게시글을 올리지 못했어요")
                DsStatusScreen(
                    topTitle: viewModel.isEdit ? "게시글 수정" : "게시글 등록",
                    icon: .wifiOff,
                    tone: .negative,
                    title: failedTitle,
                    message: viewModel.needsPhotoReview
                        ? "사진이 이미 반영됐을 수 있어요. 게시글에서 확인해 주세요."
                        : savedID != nil
                            ? "사진 변경을 완료하지 못했어요. 연결을 확인한 뒤 다시 시도해 주세요."
                            : "작성한 내용은 그대로 남아 있어요.\n연결을 확인한 뒤 다시 올려 주세요.",
                    primaryLabel: viewModel.needsPhotoReview ? "게시글 확인" : "다시 올리기",
                    onPrimary: {
                        if viewModel.needsPhotoReview, let savedID {
                            onViewSavedPost(savedID)
                        } else {
                            viewModel.submit(onDone: onPosted)
                        }
                    },
                    onBack: {
                        if viewModel.needsPhotoReview, let savedID {
                            onViewSavedPost(savedID)
                        } else {
                            viewModel.backToEditing()
                        }
                    },
                    secondaryLabel: viewModel.needsPhotoReview ? nil : (savedID == nil ? "작성 내용 확인" : "저장된 글 보기"),
                    onSecondary: {
                        if let savedID {
                            onViewSavedPost(savedID)
                        } else {
                            viewModel.backToEditing()
                        }
                    }
                )
            } else {
                ZStack {
                    DsSubScreen(
                        title: viewModel.isEdit ? "게시글 수정" : "글쓰기",
                        onBack: handleBack,
                        interceptBack: viewModel.needsLeaveConfirm,
                        bottomBar: {
                            DsButton(
                                viewModel.isEdit ? "수정 완료" : "등록하기",
                                enabled: viewModel.canSubmit
                            ) {
                                viewModel.submit(onDone: onPosted)
                            }
                        }
                    ) {
                        if !viewModel.isLoadingEditData {
                            formBody
                        }
                    }
                    .overlay {
                        DsSubmittingOverlay(
                            visible: viewModel.phase == .submitting || viewModel.isLoadingEditData
                        )
                    }

                    if showLeaveDialog {
                        DsDialog(
                            title: viewModel.isEdit ? "수정을 그만둘까요?" : "작성을 그만둘까요?",
                            message: viewModel.isEdit ? "고친 내용이 사라져요." : "지금까지 쓴 내용이 사라져요.",
                            confirmLabel: "그만두기",
                            dismissLabel: "계속 쓰기",
                            destructive: true,
                            onConfirm: {
                                showLeaveDialog = false
                                onBack()
                            },
                            onDismiss: {
                                showLeaveDialog = false
                            }
                        )
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: selectedPickerItems) { _, items in
            guard !items.isEmpty else { return }
            let picked = items
            selectedPickerItems = []
            Task {
                for item in picked {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await MainActor.run {
                            viewModel.addLocalPhotoData(data)
                        }
                    }
                }
            }
        }
        .fullScreenCover(item: $viewerSession) { session in
            CommunityPhotoViewer(photos: session.photos, startIndex: session.startIndex) {
                viewerSession = nil
            }
        }
    }

    private func handleBack() {
        if viewModel.needsLeaveConfirm {
            showLeaveDialog = true
        } else {
            onBack()
        }
    }

    private var formBody: some View {
        let draft = viewModel.draft
        let remainingPhotos = max(1, CommunityPostDraft.photoMax - draft.photos.count)
        let formattedBodyCount = draft.body.count.formatted(.number.locale(Locale(identifier: "ko_KR")))
        let formattedBodyMax = CommunityPostDraft.bodyMax.formatted(.number.locale(Locale(identifier: "ko_KR")))

        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("게시글 분류 (필수)")
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)

                FlowCategoryLayout(spacing: 8) {
                    ForEach(CommunityPostCategory.writableCases) { category in
                        DsChip(category.label, selected: draft.category == category) {
                            viewModel.selectCategory(category)
                        }
                    }
                }
            }

            VStack(alignment: .trailing, spacing: 6) {
                DsInputField(
                    text: Binding(
                        get: { viewModel.draft.title },
                        set: { viewModel.updateTitle($0) }
                    ),
                    label: "제목",
                    placeholder: "제목을 입력해 주세요 (\(CommunityPostDraft.titleMin)자 이상)"
                )
                Text("\(draft.title.count) / \(CommunityPostDraft.titleMax)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            VStack(alignment: .trailing, spacing: 6) {
                DsInputField(
                    text: Binding(
                        get: { viewModel.draft.body },
                        set: { viewModel.updateBody($0) }
                    ),
                    label: "내용",
                    placeholder: "동네 창작자·제공자와 나누고 싶은 소식을 적어 주세요.",
                    singleLine: false,
                    minHeight: 120
                )
                Text("\(formattedBodyCount) / \(formattedBodyMax)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if draft.photos.count < CommunityPostDraft.photoMax {
                        PhotosPicker(
                            selection: $selectedPickerItems,
                            maxSelectionCount: remainingPhotos,
                            matching: .images
                        ) {
                            addPhotoTile(count: draft.photos.count)
                        }
                        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
                        .accessibilityLabel("사진 추가 \(draft.photos.count)/\(CommunityPostDraft.photoMax)")
                    }

                    ForEach(Array(draft.photos.enumerated()), id: \.element.id) { index, photo in
                        attachedPhotoThumb(photo) {
                            let viewerPhotos: [CommunityViewerPhoto] = draft.photos.map { item in
                                switch item {
                                case .existing(_, let url): return .remote(url)
                                case .local(let id, let data): return .local(id: id, data: data)
                                }
                            }
                            viewerSession = WriteViewerSession(photos: viewerPhotos, startIndex: index)
                        } onRemove: {
                            viewModel.removePhoto(id: photo.id)
                        }
                    }
                }
            }

            if draft.isComplete {
                Text("✓ 필수 항목을 모두 입력했어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.text)
            } else {
                Text("결제·배송 기능은 없어요. 불법·위험 물품은 올릴 수 없어요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    private func addPhotoTile(count: Int) -> some View {
        VStack(spacing: 4) {
            DsIcon(.camera, size: 22, color: DsColor.textSub)
            Text("\(count)/\(CommunityPostDraft.photoMax)")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
        }
        .frame(width: 80, height: 80)
        .overlay {
            RoundedRectangle(cornerRadius: DsRadius.sm)
                .strokeBorder(
                    DsColor.line,
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
        }
    }

    private func attachedPhotoThumb(
        _ item: PostPhotoItem,
        onOpen: @escaping () -> Void,
        onRemove: @escaping () -> Void
    ) -> some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onOpen) {
                Group {
                    switch item {
                    case .existing(_, let url):
                        DsImage(url: url, contentDescription: "첨부한 사진", cornerRadius: DsRadius.sm)
                    case .local(_, let data):
                        if let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 80, height: 80)
                                .clipped()
                        } else {
                            DsColor.skeleton
                        }
                    }
                }
                .frame(width: 80, height: 80)
                .background(DsColor.skeleton)
                .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))

            Button(action: onRemove) {
                ZStack {
                    Circle()
                        .fill(DsColor.shade)
                        .frame(width: 22, height: 22)
                    DsIcon(.close, size: 12, color: DsColor.onMedia)
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("사진 빼기")
        }
        .frame(width: 80, height: 80)
    }
}

/// POST 게시글 등록 완료 화면.
struct PostPostedView: View {
    let onViewPost: () -> Void
    let onFeed: () -> Void

    var body: some View {
        DsStatusScreen(
            topTitle: "게시글 등록",
            icon: .check,
            tone: .positive,
            title: "게시글을 올렸어요",
            message: "동네생활 피드에서 다른 창작자들이\n글을 볼 수 있어요.",
            primaryLabel: "게시글 보기",
            onPrimary: onViewPost,
            onBack: onFeed,
            secondaryLabel: "동네생활로",
            onSecondary: onFeed
        )
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
    }
}

/// 칩 묶음을 자동으로 줄바꿈 배치하는 레이아웃.
private struct FlowCategoryLayout: Layout {
    let spacing: CGFloat

    init(spacing: CGFloat = 8) {
        self.spacing = spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : currentX, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
