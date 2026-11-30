import SwiftUI

/// 가격 제안 내역 한 줄 모델.
struct DsOfferRow: Identifiable, Equatable, Sendable {
    let fromMe: Bool
    let who: String
    let amount: String
    let message: String
    let at: String
    let accepted: Bool
    let rejected: Bool
    let rejectionMessage: String

    var id: String {
        "\(fromMe)-\(who)-\(amount)-\(at)-\(message)-\(accepted)-\(rejected)-\(rejectionMessage)"
    }

    init(
        fromMe: Bool,
        who: String,
        amount: String,
        message: String = "",
        at: String = "",
        accepted: Bool = false,
        rejected: Bool = false,
        rejectionMessage: String = ""
    ) {
        self.fromMe = fromMe
        self.who = who
        self.amount = amount
        self.message = message
        self.at = at
        self.accepted = accepted
        self.rejected = rejected
        self.rejectionMessage = rejectionMessage
    }
}

/// 가격 제안 내역 목록(비어 있으면 그리지 않는다).
struct DsOfferHistory: View {
    let rows: [DsOfferRow]

    init(rows: [DsOfferRow]) {
        self.rows = rows
    }

    init(_ rows: [DsOfferRow]) {
        self.rows = rows
    }

    var body: some View {
        if !rows.isEmpty {
            VStack(spacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(row.who)
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.text)
                            if row.accepted {
                                DsBadge("합의", color: DsColor.pointText)
                            }
                            if row.rejected {
                                DsBadge("거절", color: DsColor.danger)
                            }
                            Text(row.at)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(row.amount)
                                .dsTypography(DsType.bodyBold)
                                .foregroundStyle(DsColor.text)
                                .fixedSize()
                        }

                        if !row.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(row.message)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        if !row.rejectionMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("거절 사유: \(row.rejectionMessage)")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.danger)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        row.fromMe ? DsColor.pointTint : DsColor.surface,
                        in: RoundedRectangle(cornerRadius: DsRadius.sm)
                    )
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// 원화 금액 표기 포맷터 (예: `"85000"` → `"85,000원"`).
enum DsWonFormatter {
    static func format(_ rawDigits: String) -> String {
        let digits = rawDigits.filter { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty else { return "" }
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        let normalized = trimmed.isEmpty ? "0" : trimmed
        var grouped = ""
        grouped.reserveCapacity(normalized.count + normalized.count / 3 + 1)
        for (index, ch) in normalized.enumerated() {
            if index > 0 && (normalized.count - index) % 3 == 0 {
                grouped.append(",")
            }
            grouped.append(ch)
        }
        return grouped + "원"
    }
}
