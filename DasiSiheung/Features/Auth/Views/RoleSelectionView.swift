import SwiftUI

struct RoleSelectionView: View {
    @Bindable var model: RoleSelectionModel
    var onBack: (() -> Void)? = nil
    let onConfirmed: (AccountRole) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: DsSpace.gutter) {
                    DsAppIcon()

                    VStack(alignment: .leading, spacing: DsSpace.sm) {
                        Text("어떻게 이용하실 건가요?")
                            .dsTypography(DsType.display)
                            .foregroundStyle(DsColor.text)
                        Text("고른 유형에 맞는 화면으로 시작해요.\n나중에 설정에서 바꿀 수 있어요.")
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                    }

                    Spacer().frame(height: 8)

                    RoleOptionCard(
                        title: "창작자",
                        description: "빈 공간을 찾아 전시·팝업·모임을 열어요",
                        tags: "공간 둘러보기 · 이용 신청 · 동네생활",
                        selected: model.selectedRole == .creator
                    ) {
                        model.selectedRole = .creator
                    }

                    RoleOptionCard(
                        title: "공간 제공자",
                        description: "내 빈 상가를 창작자에게 단기로 빌려줘요",
                        tags: "공간 등록 · 받은 신청 관리 · 예약 확정",
                        selected: model.selectedRole == .provider
                    ) {
                        model.selectedRole = .provider
                    }

                    if let error = model.error {
                        Text(error)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.danger)
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 24)
                .padding(.bottom, DsSpace.gutter)
            }
            .dsScrollEdgeEffect(.all)
            .navigationTitle(onBack == nil ? "" : "가입 유형")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(model.isSaving)

            VStack(spacing: DsSpace.sm) {
                DsPrimaryButton(
                    model.selectedRole == .creator ? "창작자로 시작하기" : "공간 제공자로 시작하기",
                    loading: model.isSaving
                ) {
                    Task { await model.confirm(model.selectedRole) }
                }

                Text("설정 > 계정 전환에서 언제든 바꿀 수 있어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(DsColor.bg.ignoresSafeArea())
        .onAppear {
            consumeConfirmedRoleIfNeeded()
        }
        .onChange(of: model.confirmedRole) { _, _ in
            consumeConfirmedRoleIfNeeded()
        }
    }

    private func consumeConfirmedRoleIfNeeded() {
        guard let role = model.confirmedRole else { return }
        onConfirmed(role)
        model.consumed()
    }
}

private struct RoleOptionCard: View {
    let title: String
    let description: String
    let tags: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Circle()
                    .strokeBorder(selected ? DsColor.point : DsColor.lineStrong, lineWidth: selected ? 7 : 2)
                    .frame(width: 22, height: 22)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .dsTypography(DsType.title)
                        .foregroundStyle(DsColor.text)
                    Text(description)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                        .multilineTextAlignment(.leading)
                    Text(tags)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: DsRadius.card)
                    .fill(selected ? DsColor.pointTint : DsColor.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DsRadius.card)
                    .strokeBorder(selected ? DsColor.point : DsColor.line, lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }
}
