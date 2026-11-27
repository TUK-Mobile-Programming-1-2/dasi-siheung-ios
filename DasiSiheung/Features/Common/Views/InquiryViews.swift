import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - InquiryView

struct InquiryView: View {
    private let onBack: () -> Void
    private let onOpenHistory: (() -> Void)?

    @State private var viewModel: InquiryViewModel
    @State private var selectedType: String = commonInquiryTypes[0]
    @State private var content: String = ""
    @State private var localPhotos: [LocalPickedPhoto] = []
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var toast = DsToastState()

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        ownerId: Int64? = nil,
        onBack: @escaping () -> Void,
        onOpenHistory: (() -> Void)? = nil
    ) {
        self.onBack = onBack
        self.onOpenHistory = onOpenHistory
        _viewModel = State(initialValue: InquiryViewModel(service: service, ownerId: ownerId))
    }

    var body: some View {
        let pending = viewModel.pending
        let submitted = pending != nil
        let activeType = pending?.type ?? selectedType
        let activePhotos = pending?.photosData ?? localPhotos.map(\.data)
        let contentBinding = Binding<String>(
            get: { pending?.content ?? content },
            set: { content = String($0.prefix(InquiryViewModel.contentMaxLength)) }
        )

        DsSubScreen(
            title: "1:1 문의",
            onBack: onBack,
            toast: toast,
            bottomBar: {
                VStack(spacing: 8) {
                    let canSend = (submitted || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) && !viewModel.busy
                    DsButton(submitted ? "사진 다시 보내기" : "문의 보내기", enabled: canSend) {
                        let sendType = activeType
                        let sendContent = pending?.content ?? content
                        let sendPhotos = pending?.photosData ?? localPhotos.map(\.data)
                        Task {
                            await viewModel.send(
                                type: sendType,
                                content: sendContent,
                                photosData: sendPhotos,
                                onSent: {
                                    content = ""
                                    localPhotos = []
                                    toast.show("문의를 보냈어요. 답변이 오면 알려 드릴게요")
                                },
                                onFailed: { message in
                                    toast.show(message, tone: .error)
                                }
                            )
                        }
                    }

                    if submitted {
                        DsButton("접수된 문의로 마치기", style: .ghost, enabled: !viewModel.busy) {
                            viewModel.finishAcceptedInquiry {
                                content = ""
                                localPhotos = []
                                toast.show("접수된 문의를 확인했어요")
                            }
                        }
                    }
                }
            }
        ) {
            Spacer().frame(height: 16)

            if let onOpenHistory {
                DsButton("내 문의 내역", style: .secondary, enabled: !viewModel.busy) {
                    onOpenHistory()
                }
                Spacer().frame(height: 16)
            }

            Text("문의 유형")
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 8)

            Menu {
                ForEach(commonInquiryTypes, id: \.self) { type in
                    Button(type) {
                        selectedType = type
                    }
                }
            } label: {
                HStack {
                    Text("\(activeType) ▾")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.text)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .overlay {
                    RoundedRectangle(cornerRadius: DsRadius.sm)
                        .strokeBorder(DsColor.lineStrong, lineWidth: 1)
                }
            }
            .disabled(submitted || viewModel.busy)
            .accessibilityLabel("문의 유형 고르기")

            Spacer().frame(height: 16)
            DsInputField(
                text: contentBinding,
                label: "문의 내용",
                placeholder: "내용을 자세히 적어 주시면 더 빨리 도와드릴 수 있어요. (최대 1,000자)",
                singleLine: false,
                minHeight: 140,
                enabled: !submitted && !viewModel.busy
            )

            Spacer().frame(height: 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let photoMax = InquiryViewModel.photoMaxCount
                    let currentCount = localPhotos.count
                    if !submitted && currentCount < photoMax {
                        let remaining = max(1, photoMax - currentCount)
                        PhotosPicker(
                            selection: $pickedItems,
                            maxSelectionCount: remaining,
                            matching: .images
                        ) {
                            CommonDashedAddTile(
                                icon: .camera,
                                label: "사진 \(currentCount)/\(photoMax)",
                                height: 88,
                                width: 88
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.busy)
                    }

                    ForEach(Array(activePhotos.enumerated()), id: \.offset) { index, data in
                        InquiryPhotoTile(
                            data: data,
                            removable: !submitted && !viewModel.busy
                        ) {
                            if localPhotos.indices.contains(index) {
                                localPhotos.remove(at: index)
                            }
                        }
                    }
                }
            }

            Spacer().frame(height: 16)
            if submitted {
                Text("문의 내용은 접수됐어요. 선택한 사진의 전송을 다시 확인해 주세요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            Text("평일 10:00~18:00에 순서대로 답변해요. 답변이 오면 알림으로 알려 드릴게요.")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 16)
        }
        .toolbar(.hidden, for: .tabBar)
        .overlay {
            DsSubmittingOverlay(visible: viewModel.busy)
        }
        .task {
            await viewModel.syncOwnerFromSession()
        }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty, !submitted, !viewModel.busy else {
                pickedItems = []
                return
            }
            let selection = items
            pickedItems = []
            Task {
                await loadInquiryPhotos(selection)
            }
        }
    }

    private func loadInquiryPhotos(_ items: [PhotosPickerItem]) async {
        var added: [LocalPickedPhoto] = []
        var rejected = false

        for item in items {
            guard localPhotos.count + added.count < InquiryViewModel.photoMaxCount else { break }
            guard let raw = try? await item.loadTransferable(type: Data.self),
                  let compressed = Self.prepareInquiryJPEG(raw) else {
                rejected = true
                continue
            }
            let id = item.itemIdentifier ?? UUID().uuidString
            if !localPhotos.contains(where: { $0.id == id }) && !added.contains(where: { $0.id == id }) {
                added.append(LocalPickedPhoto(id: id, data: compressed))
            }
        }

        if !added.isEmpty {
            localPhotos.append(contentsOf: added)
        }
        if rejected {
            toast.show("사진은 JPG·PNG·WEBP 형식으로 한 장당 10MB, 최대 3장까지 보낼 수 있어요.", tone: .error)
        }
    }

    private static func prepareInquiryJPEG(_ input: Data) -> Data? {
        guard input.count <= 10 * 1024 * 1024 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ]
        guard let source = CGImageSourceCreateWithData(input as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        for quality in [0.82, 0.65] {
            let buffer = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil) else {
                return nil
            }
            CGImageDestinationAddImage(
                destination,
                image,
                [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
            )
            if CGImageDestinationFinalize(destination), buffer.length <= 2 * 1024 * 1024 {
                return buffer as Data
            }
        }
        return nil
    }
}

private struct InquiryPhotoTile: View {
    let data: Data
    let removable: Bool
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    DsColor.skeleton
                }
            }
            .frame(width: 88, height: 88)
            .clipped()

            if removable {
                Button(action: onRemove) {
                    ZStack {
                        Circle()
                            .fill(DsColor.shade)
                            .frame(width: 22, height: 22)
                        DsIcon(.close, size: 14, color: DsColor.onMedia)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("사진 빼기")
            }
        }
        .frame(width: 88, height: 88)
        .background(DsColor.skeleton)
        .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}

// MARK: - InquiryHistoryView & InquiryDetailView

struct InquiryHistoryView: View {
    private let onBack: () -> Void
    private let onOpenDetail: (Int64) -> Void
    @State private var viewModel: InquiryHistoryViewModel

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void,
        onOpenDetail: @escaping (Int64) -> Void = { _ in }
    ) {
        self.onBack = onBack
        self.onOpenDetail = onOpenDetail
        _viewModel = State(initialValue: InquiryHistoryViewModel(detailId: nil, service: service))
    }

    var body: some View {
        let isFailed = viewModel.listState.isFailed

        DsSubScreen(title: "내 문의 내역", onBack: onBack, scroll: !isFailed) {
            if isFailed {
                CommonLoadContent(
                    state: viewModel.listState,
                    failedTitle: "문의 내역을 불러오지 못했어요",
                    onRetry: { viewModel.retry() }
                ) { _ in
                    EmptyView()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer().frame(height: 16)
                CommonLoadContent(
                    state: viewModel.listState,
                    failedTitle: "문의 내역을 불러오지 못했어요",
                    onRetry: { viewModel.retry() }
                ) { entries in
                    if entries.isEmpty {
                        Text("아직 보낸 문의가 없어요.")
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(entries) { entry in
                                let subtitle = [entry.category, entry.createdDate, entry.status]
                                    .compactMap { $0 }
                                    .joined(separator: " · ")
                                DsListRow(entry.previewTitle, subtitle: subtitle, onClick: {
                                    onOpenDetail(entry.id)
                                })
                            }
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}

struct InquiryDetailView: View {
    private let onBack: () -> Void
    @State private var viewModel: InquiryHistoryViewModel

    init(
        inquiryId: Int64,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        onBack: @escaping () -> Void
    ) {
        self.onBack = onBack
        _viewModel = State(initialValue: InquiryHistoryViewModel(detailId: inquiryId, service: service))
    }

    var body: some View {
        DsSubScreen(title: "문의 상세", onBack: onBack) {
            Spacer().frame(height: 16)
            CommonLoadContent(
                state: viewModel.detailState,
                failedTitle: "문의 내역을 불러오지 못했어요",
                onRetry: { viewModel.retry() }
            ) { entry in
                if let entry {
                    VStack(alignment: .leading, spacing: 12) {
                        if let status = entry.status {
                            DsBadge(status)
                        }
                        let meta = [entry.category, entry.createdDate]
                            .compactMap { $0 }
                            .joined(separator: " · ")
                        if !meta.isEmpty {
                            Text(meta)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        Text("문의 내용")
                            .dsTypography(DsType.headingL)
                            .foregroundStyle(DsColor.text)
                        Text(entry.content)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.text)
                        if let photoCount = entry.photoCount {
                            Text("첨부 사진 \(photoCount)장")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        if let answer = entry.answer {
                            Spacer().frame(height: 4)
                            Text("답변")
                                .dsTypography(DsType.headingL)
                                .foregroundStyle(DsColor.text)
                            if let answeredDate = entry.answeredDate {
                                Text(answeredDate)
                                    .dsTypography(DsType.caption)
                                    .foregroundStyle(DsColor.textSub)
                            }
                            Text(answer)
                                .dsTypography(DsType.body)
                                .foregroundStyle(DsColor.text)
                        }
                    }
                    .padding(.bottom, 24)
                } else {
                    Text("문의 내역을 찾을 수 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }
}
