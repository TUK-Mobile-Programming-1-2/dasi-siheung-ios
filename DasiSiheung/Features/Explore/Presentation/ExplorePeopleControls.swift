import SwiftUI

struct ExplorePeopleStepper: View {
    @Binding var value: Int
    let max: Int

    private var upperBound: Int {
        Swift.max(1, max)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        HStack(spacing: 0) {
            DsIconButton(
                .minus,
                accessibilityLabel: "인원 줄이기",
                tint: value > 1 ? DsColor.text : DsColor.inactive
            ) {
                if value > 1 {
                    value = min(upperBound, value - 1)
                }
            }
            .disabled(value <= 1)

            Text("\(value)명")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("인원 \(value)명")

            DsIconButton(
                .plus,
                accessibilityLabel: "인원 늘리기",
                tint: value < upperBound ? DsColor.text : DsColor.inactive
            ) {
                if value < upperBound {
                    value = Swift.max(1, value + 1)
                }
            }
            .disabled(value >= upperBound)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(DsColor.bg, in: shape)
        .overlay {
            shape.strokeBorder(DsColor.lineStrong, lineWidth: 1)
        }
    }
}

struct PeopleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var people: Int
    let maxPeople: Int
    let onClear: (() -> Void)?
    let select: (Int) -> Void

    init(_ count: Int, maxPeople: Int, onClear: (() -> Void)? = nil, select: @escaping (Int) -> Void) {
        let safeMax = max(1, maxPeople)
        self.maxPeople = safeMax
        self.onClear = onClear
        self.select = select
        _people = State(initialValue: min(max(1, count), safeMax))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Text("이용 인원")
                    .dsTypography(DsType.titleL)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let onClear {
                    Button("선택 해제") {
                        onClear()
                        dismiss()
                    }
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.textSub)
                    .frame(minHeight: 36)
                }
            }

            Spacer().frame(height: 16)

            ExplorePeopleStepper(value: $people, max: maxPeople)

            Spacer().frame(height: 8)

            Text("최대 \(maxPeople)명까지 고를 수 있어요")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            Spacer().frame(height: 16)

            DsPrimaryButton("확인") {
                select(people)
                dismiss()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DsColor.bg.ignoresSafeArea())
        .tint(DsColor.text)
        .presentationDetents([.height(250)])
        .presentationDragIndicator(.visible)
    }
}
