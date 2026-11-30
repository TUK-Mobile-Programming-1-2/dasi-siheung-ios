import SwiftUI

struct ExploreFavButton: View {
    let isFavorite: Bool
    let disabled: Bool
    let onPhoto: Bool
    let iconSize: CGFloat
    let action: () -> Void

    init(
        isFavorite: Bool,
        disabled: Bool = false,
        onPhoto: Bool = true,
        iconSize: CGFloat = 24,
        action: @escaping () -> Void
    ) {
        self.isFavorite = isFavorite
        self.disabled = disabled
        self.onPhoto = onPhoto
        self.iconSize = iconSize
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if isFavorite {
                    DsIcon(.heartFill, size: iconSize, color: DsColor.point)
                } else if onPhoto {
                    DsIcon(.heart, size: iconSize, color: DsColor.onMedia)
                        .shadow(color: DsColor.shade, radius: 2, y: 1)
                } else {
                    DsIcon(.heart, size: iconSize, color: DsColor.text)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .disabled(disabled)
        .accessibilityLabel("찜")
        .accessibilityValue(isFavorite ? "찜함" : "찜 안 함")
    }
}

struct ExploreRatingRow: View {
    let rating: Double
    let count: Int
    let starSize: CGFloat

    init(rating: Double, count: Int, starSize: CGFloat = 12) {
        self.rating = rating
        self.count = count
        self.starSize = starSize
    }

    private var formattedRating: String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rating)
    }

    var body: some View {
        HStack(spacing: 3) {
            DsIcon(.starFill, size: starSize, color: DsColor.star)
            Text(formattedRating)
                .dsTypography(DsType.captionBold)
                .foregroundStyle(DsColor.text)
            Text("(\(count))")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("별점 \(formattedRating), 후기 \(count)개")
    }
}

struct ExplorePriceText: View {
    let dailyPrice: Int
    let large: Bool

    init(dailyPrice: Int, large: Bool = false) {
        self.dailyPrice = dailyPrice
        self.large = large
    }

    var body: some View {
        if dailyPrice <= 0 {
            Text("가격 문의")
                .dsTypography(large ? DsType.price : DsType.labelBold)
                .foregroundStyle(DsColor.textSub)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(ExploreFormat.won(dailyPrice))
                    .dsTypography(large ? DsType.price : DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Text("/일")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

enum ExploreEquipmentStatus {
    case included, extra, bringOwn, unknown

    var label: String {
        switch self {
        case .included: "포함"
        case .extra: "추가 비용"
        case .bringOwn: "직접 준비"
        case .unknown: "정보 없음"
        }
    }
}

struct ExploreEquipmentRow: View {
    let name: String
    let note: String
    let status: ExploreEquipmentStatus
    let divider: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    Text(note)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                let badgeColors: (bg: Color, fg: Color) = {
                    switch status {
                    case .included: (DsColor.pointTint, DsColor.pointText)
                    case .extra: (DsColor.surface, DsColor.text)
                    case .bringOwn: (DsColor.surface, DsColor.textSub)
                    case .unknown: (DsColor.bg, DsColor.textSub)
                    }
                }()
                Text(status.label)
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(badgeColors.fg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(badgeColors.bg, in: Capsule())
                    .overlay {
                        if status == .unknown {
                            Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                        }
                    }
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)

            if divider {
                DsDivider()
            }
        }
    }
}

extension ExploreActivity {
    var shortLabel: String {
        String(label.prefix { $0 != " " })
    }
}

extension ExploreFilter {
    var activeCount: Int {
        regions.count
            + activities.count
            + facilities.count
            + (negotiable ? 1 : 0)
            + (minPrice > 0 || (maxPrice ?? 0) > 0 ? 1 : 0)
            + (period != nil ? 1 : 0)
            + (people != nil ? 1 : 0)
    }
}
