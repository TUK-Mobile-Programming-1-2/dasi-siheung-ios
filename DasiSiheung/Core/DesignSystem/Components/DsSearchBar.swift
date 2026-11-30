import SwiftUI

/// 검색 바: 뒤로(검색 닫기) + 회색 알약 입력란 + 지우기(×). 열리면 바로 포커스된다.
struct DsSearchBar: View {
    @Binding var text: String
    let placeholder: String
    let onSearch: () -> Void
    let onClose: () -> Void

    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        placeholder: String = "검색어를 입력해 주세요",
        onSearch: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self._text = text
        self.placeholder = placeholder
        self.onSearch = onSearch
        self.onClose = onClose
    }

    var body: some View {
        HStack(spacing: 0) {
            DsIconButton(.back, accessibilityLabel: "검색 닫기") {
                onClose()
            }

            HStack(spacing: 10) {
                DsIcon(.search, size: 20, color: DsColor.text)
                ZStack(alignment: .leading) {
                    if text.isEmpty {
                        Text(placeholder)
                            .dsTypography(DsType.label)
                            .foregroundStyle(DsColor.textSub)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $text)
                        .dsTypography(DsType.label)
                        .foregroundStyle(DsColor.text)
                        .tint(DsColor.point)
                        .submitLabel(.search)
                        .onSubmit(onSearch)
                        .focused($isFocused)
                        .accessibilityLabel("검색어 입력")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        DsIcon(.close, size: 18, color: DsColor.textSub)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .frame(height: 44)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 22))
        }
        .padding(.leading, 4)
        .padding(.trailing, DsSpace.gutter)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
        .onAppear {
            isFocused = true
        }
    }
}
