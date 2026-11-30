import SwiftUI

struct ProviderRequestRow: View {
    let row: ApplicationSummaryDTO
    var headcount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.activityTitle.isEmpty ? row.spaceTitle : row.activityTitle)
                .dsTypography(DsType.subhead)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(
                [row.applicantName, row.spaceTitle, headcount.map { "\($0)명" } ?? ""]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
            )
            .dsTypography(DsType.captionStrong)
            .foregroundStyle(DsColor.textSub)

            HStack(spacing: DsSpace.sm) {
                Text("\(row.startDate) ~ \(row.endDate)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ExploreFormat.won(row.totalPrice))
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
            }

            if ["WAITING_PROVIDER", "WAITING_APPLICANT"].contains(row.negotiationStatus) {
                DsBadge("가격 협의 중", color: DsColor.pointText, background: DsColor.pointTint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
