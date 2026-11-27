import PhotosUI
import SwiftUI
import UIKit

struct PhotoRecordView: View {
    private let spaceName: String
    private let period: String
    private let onBack: () -> Void
    private let onApplicationDetail: () -> Void

    @State private var viewModel: PhotoRecordViewModel
    @State private var toast = DsToastState()
    @State private var pickedItems: [PhotosPickerItem] = []

    init(
        applicationId: String,
        spaceName: String,
        period: String,
        service: (any PhotoRecordServiceProtocol)? = nil,
        onBack: @escaping () -> Void,
        onApplicationDetail: @escaping () -> Void = {}
    ) {
        self.spaceName = spaceName
        self.period = period
        self.onBack = onBack
        self.onApplicationDetail = onApplicationDetail
        _viewModel = State(
            initialValue: PhotoRecordViewModel(
                applicationId: applicationId,
                service: service ?? LivePhotoRecordService()
            )
        )
    }

    var body: some View {
        Group {
            switch viewModel.phase {
            case .saved:
                DsStatusScreen(
                    topTitle: "사진 기록",
                    icon: .check,
                    tone: .positive,
                    title: "사진 기록을 저장했어요",
                    message: "이용 전후 상태를 기록했어요.\n제공자와 운영자가 확인할 수 있어요.",
                    primaryLabel: "신청 상세 보기",
                    onPrimary: onApplicationDetail,
                    onBack: { viewModel.backToEditing() },
                    secondaryLabel: "사진 기록으로",
                    onSecondary: { viewModel.backToEditing() }
                )
            case .failed:
                DsStatusScreen(
                    topTitle: "사진 업로드",
                    icon: .image,
                    tone: .negative,
                    title: "사진을 올리지 못했어요",
                    message: viewModel.errorMessage ?? "실패한 사진은 다시 올릴 수 있어요.\n원본 사진은 지우지 말고 다시 시도해 주세요.",
                    primaryLabel: "다시 올리기",
                    onPrimary: { Task { await viewModel.save() } },
                    onBack: { viewModel.backToEditing() },
                    secondaryLabel: "사진 기록으로",
                    onSecondary: { viewModel.backToEditing() }
                )
            case .editing, .saving:
                editingBody
                    .overlay {
                        DsSubmittingOverlay(visible: viewModel.phase == .saving)
                    }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .task {
            await viewModel.loadUploaded()
        }
        .onChange(of: viewModel.errorMessage) { _, msg in
            if viewModel.phase == .editing, let msg {
                toast.show(msg, tone: .error)
                viewModel.consumeError()
            }
        }
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            let selected = items
            pickedItems = []
            Task {
                await loadPickedPhotos(selected)
            }
        }
    }

    private var editingBody: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        return DsSubScreen(
            title: "사진 기록",
            onBack: onBack,
            toast: toast,
            bottomBar: {
                DsButton(
                    "사진 기록 저장",
                    enabled: viewModel.hasPendingLocalPhotos && viewModel.phase == .editing
                ) {
                    Task { await viewModel.save() }
                }
            }
        ) {
            Spacer().frame(height: 16)
            DsInfoBox {
                Text("신청 공간")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(spaceName)
                    .dsTypography(DsType.headingL)
                    .foregroundStyle(DsColor.text)
                Text(period)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            Spacer().frame(height: 16)
            DsPillSegmented(
                options: ["사용 전", "사용 후 원상복구"],
                selectedIndex: viewModel.tab
            ) { index in
                viewModel.selectTab(index)
            }

            Spacer().frame(height: 16)
            LazyVGrid(columns: columns, spacing: 8) {
                let currentCount = viewModel.currentTotalCount
                let photoMax = PhotoRecordViewModel.photoMax
                if currentCount < photoMax {
                    let remaining = max(1, photoMax - currentCount)
                    PhotosPicker(
                        selection: $pickedItems,
                        maxSelectionCount: remaining,
                        matching: .images
                    ) {
                        CommonDashedAddTile(
                            icon: .plus,
                            label: "\(currentCount)/\(photoMax)",
                            height: 104
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.phase == .saving)
                }

                ForEach(viewModel.currentUploaded) { photo in
                    UploadedActivityPhotoTile(photo: photo) {
                        Task { await viewModel.deleteUploaded(photoId: photo.id) }
                    }
                }

                ForEach(viewModel.currentLocal) { local in
                    LocalActivityPhotoTile(photo: local) {
                        viewModel.remove(id: local.id)
                    }
                }
            }

            Spacer().frame(height: 16)
            Text("업로드 중인 사진은 끝나면 목록에 보여요. 실패한 사진은 다시 올릴 수 있어요.")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            Spacer().frame(height: 16)
            DsInfoBox {
                Text("퇴실 전 사용 후 사진을 꼭 올려 주세요")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Text("원상복구 분쟁을 막기 위해 제공자와 운영자가 확인해요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text("이용 전 사진은 시작 하루 전~종료일, 이용 후 사진은 시작일~종료 7일 뒤까지 올릴 수 있어요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            Spacer().frame(height: 16)
        }
    }

    private func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        var loaded: [LocalPickedPhoto] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                let id = item.itemIdentifier ?? UUID().uuidString
                loaded.append(LocalPickedPhoto(id: id, data: data))
            }
        }
        if !loaded.isEmpty {
            viewModel.add(loaded)
        }
    }
}

private struct UploadedActivityPhotoTile: View {
    let photo: RecordedPhoto
    let onDelete: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            DsImage(url: photo.url, contentDescription: "저장된 활동 사진", cornerRadius: DsRadius.sm)
                .frame(height: 104)
                .overlay(alignment: .bottomLeading) {
                    Text("저장됨")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.onMedia)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(DsColor.shade, in: RoundedRectangle(cornerRadius: 6))
                        .padding(4)
                }

            Button(action: onDelete) {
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
            .accessibilityLabel("저장된 사진 삭제")
        }
        .frame(height: 104)
        .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}

private struct LocalActivityPhotoTile: View {
    let photo: LocalPickedPhoto
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.clear
                .frame(height: 104)
                .overlay {
                    if let uiImage = UIImage(data: photo.data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        DsColor.skeleton
                    }
                }
                .clipped()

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
        .frame(height: 104)
        .background(DsColor.skeleton)
        .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}

struct CommonDashedAddTile: View {
    let icon: DsIconName
    let label: String
    let height: CGFloat
    var width: CGFloat? = nil

    var body: some View {
        VStack(spacing: 6) {
            DsIcon(icon, size: 22, color: DsColor.textSub)
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .overlay {
            RoundedRectangle(cornerRadius: DsRadius.sm)
                .strokeBorder(
                    DsColor.inactive,
                    style: StrokeStyle(lineWidth: 1, dash: [6, 4])
                )
        }
        .contentShape(RoundedRectangle(cornerRadius: DsRadius.sm))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("사진 추가, \(label)")
        .accessibilityAddTraits(.isButton)
    }
}
