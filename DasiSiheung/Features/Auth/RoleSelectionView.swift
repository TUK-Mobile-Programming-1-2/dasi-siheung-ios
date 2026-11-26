import SwiftUI

struct RoleSelectionView: View {
    let onSelectRole: (AccountRole) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DsSpace.gutter) {
                VStack(alignment: .leading, spacing: DsSpace.sm) {
                    Text("다시, 시흥")
                        .font(.largeTitle.bold())
                        .foregroundStyle(DsColor.text)
                    Text("시흥의 빈 상가와 창작자의 단기 활동을 연결합니다")
                        .font(.subheadline)
                        .foregroundStyle(DsColor.textSub)
                }
                .padding(.top, 24)

                VStack(spacing: DsSpace.md) {
                    ForEach(AccountRole.allCases) { role in
                        Button {
                            onSelectRole(role)
                        } label: {
                            HStack(spacing: DsSpace.md) {
                                Image(systemName: role == .creator ? "sparkles" : "building.2.fill")
                                    .font(.title2)
                                    .foregroundStyle(DsColor.point)
                                    .frame(width: 44, height: 44)
                                    .background(DsColor.pointTint)
                                    .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))

                                VStack(alignment: .leading, spacing: DsSpace.xs) {
                                    Text(role.title)
                                        .font(.headline)
                                        .foregroundStyle(DsColor.text)
                                    Text(role.subtitle)
                                        .font(.footnote)
                                        .foregroundStyle(DsColor.textSub)
                                        .multilineTextAlignment(.leading)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(DsColor.textSub)
                            }
                            .padding(DsSpace.gutter)
                            .background(DsColor.surfaceRaised)
                            .overlay(
                                RoundedRectangle(cornerRadius: DsRadius.md)
                                    .stroke(DsColor.line, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: DsRadius.md))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, DsSpace.sm)

                Spacer()
            }
            .padding(.horizontal, DsSpace.gutter)
            .background(DsColor.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
