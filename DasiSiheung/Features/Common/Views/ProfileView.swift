import PhotosUI
import SwiftUI

struct ProfileView: View {
    private let externalProfile: CommonMyProfile
    private let onBack: () -> Void

    @State private var viewModel: ProfileViewModel
    @State private var toast = DsToastState()
    @State private var pickedItem: PhotosPickerItem?

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = LiveAccountService(),
        onProfileUpdated: @escaping (CommonMyProfile) -> Void = { _ in },
        onBack: @escaping () -> Void
    ) {
        self.externalProfile = profile
        self.onBack = onBack
        _viewModel = State(
            initialValue: ProfileViewModel(
                profile: profile,
                service: service,
                onProfileUpdated: onProfileUpdated
            )
        )
    }

    var body: some View {
        DsSubScreen(title: "프로필 관리", onBack: onBack, toast: toast) {
            VStack(spacing: 12) {
                DsAvatar(
                    initial: String(viewModel.profile.name.prefix(1)),
                    size: 96,
                    gradient: false,
                    photoURL: viewModel.profile.photoURL
                )

                HStack(spacing: 4) {
                    let isBusy = viewModel.busy
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Text("사진 변경")
                            .dsTypography(DsType.labelBold)
                            .foregroundStyle(isBusy ? DsColor.textSub : DsColor.pointText)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)

                    if viewModel.profile.photoURL != nil {
                        Button {
                            Task {
                                await viewModel.removePhoto { result in
                                    toast.show(result, tone: ProfileViewModel.photoResultTone(result))
                                }
                            }
                        } label: {
                            Text("사진 삭제")
                                .dsTypography(DsType.labelBold)
                                .foregroundStyle(viewModel.busy ? DsColor.textSub : DsColor.pointText)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 48)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.busy)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)

            DsInputField(
                text: .constant(viewModel.profile.nickname),
                label: "닉네임",
                helper: "지금은 닉네임을 바꿀 수 없어요",
                enabled: false
            )
            Spacer().frame(height: 16)
            DsInputField(
                text: .constant(viewModel.profile.intro),
                label: "한 줄 소개",
                placeholder: "지금은 소개를 바꿀 수 없어요",
                enabled: false
            )
        }
        .toolbar(.hidden, for: .tabBar)
        .overlay {
            DsSubmittingOverlay(visible: viewModel.busy)
        }
        .onChange(of: externalProfile) { _, updated in
            viewModel.syncProfile(updated)
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
                    toast.show(ProfileViewModel.photoLimits, tone: .error)
                    return
                }
                await viewModel.changePhoto(data) { result in
                    toast.show(result, tone: ProfileViewModel.photoResultTone(result))
                }
            }
        }
    }
}
