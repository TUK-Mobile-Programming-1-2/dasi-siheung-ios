import SwiftUI

/// SET-09~11 약관 및 법적 고지 문서 화면.
struct LegalDocumentView: View {
    private let document: LegalDocument
    private let externalURL: URL?
    private let onBack: () -> Void

    @Environment(\.openURL) private var openURL

    init(
        document: LegalDocument,
        externalURL: URL? = nil,
        onBack: @escaping () -> Void
    ) {
        self.document = document
        self.externalURL = externalURL
        self.onBack = onBack
    }

    private var resolvedExternalURL: URL? {
        externalURL ?? LegalConfig.url(for: document.rawValue)
    }

    var body: some View {
        DsSubScreen(title: document.title, onBack: onBack) {
            Spacer().frame(height: 16)

            if let url = resolvedExternalURL {
                Text("운영에서 승인한 공식 \(document.title) 웹 문서로 이동해요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.text)

                Spacer().frame(height: 16)

                Button {
                    openURL(url)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("웹에서 전문 보기")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        Text(url.absoluteString)
                            .dsTypography(DsType.bodyBold)
                            .foregroundStyle(DsColor.pointText)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    .contentShape(RoundedRectangle(cornerRadius: DsRadius.sm))
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
                .accessibilityLabel("웹에서 전문 보기")
            } else if document.sections.isEmpty {
                Text(LegalDocument.unavailableNotice)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                Spacer().frame(height: 20)
                Text(section.title)
                    .dsTypography(DsType.headingL)
                    .foregroundStyle(DsColor.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer().frame(height: 6)
                Text(section.body)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            Spacer().frame(height: 24)
        }
    }
}
