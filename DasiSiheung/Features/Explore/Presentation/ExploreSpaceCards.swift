import SwiftUI

struct SpaceRow: View {
    let space: SpaceSummaryDTO
    var body: some View {
        HStack(spacing: 12) {
            DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.sm)
                .frame(width: 86, height: 80)
            VStack(alignment: .leading, spacing: 4) {
                Text(ExploreRegion(server: space.region).label)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(space.title)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                ExplorePriceText(dailyPrice: space.dailyPrice)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct SpaceCardSmall: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var metaCaption: String {
        let regionLabel = ExploreRegion(server: space.region).label
        let activityLabel = space.activityTypes.first
            .flatMap(ExploreActivity.init(rawValue:))?
            .shortLabel
        return [regionLabel, activityLabel].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.sm)
                            .frame(width: 156, height: 156)
                        if let theme = ExploreThemeLabel.label(for: space.commercialTheme) {
                            ExplorePill(theme, tone: .raised)
                                .padding(8)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(metaCaption)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                            .lineLimit(1)
                        Text(space.title)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                        ExplorePriceText(dailyPrice: space.dailyPrice)
                            .padding(.top, 4)
                    }
                }
                .frame(width: 156, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                action: onFavorite
            )
            .padding(.top, 2)
            .padding(.trailing, 2)
        }
    }
}

struct SpaceCardLarge: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var metaCaption: String {
        let regionLabel = ExploreRegion(server: space.region).label
        let activityLabel = space.activityTypes.first
            .flatMap(ExploreActivity.init(rawValue:))?
            .shortLabel
        return [activityLabel, regionLabel].compactMap { $0 }.joined(separator: " · ")
    }

    private var specCaption: String {
        var parts: [String] = []
        if space.areaSqm > 0 {
            parts.append("\(space.areaSqm)㎡")
        }
        if let cap = space.maxCapacity, cap > 0 {
            parts.append("최대 \(cap)명")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: 16)
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                        if let theme = ExploreThemeLabel.label(for: space.commercialTheme) {
                            ExplorePill(theme, tone: .raised)
                                .padding(12)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(metaCaption)
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                        }
                        Text(space.title)
                            .dsTypography(DsType.subhead)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !specCaption.isEmpty {
                            Text(specCaption)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                        }
                        ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 16))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                iconSize: 28,
                action: onFavorite
            )
            .padding(.top, 2)
            .padding(.trailing, 2)
        }
    }
}

struct SpaceListCard: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var specLine: String {
        var parts = [ExploreRegion(server: space.region).label]
        if space.areaSqm > 0 { parts.append("\(space.areaSqm)㎡") }
        if let cap = space.maxCapacity, cap > 0 { parts.append("최대 \(cap)명") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 4) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.card)
                            .frame(maxWidth: .infinity)
                            .frame(height: 204)
                        if space.availableToday {
                            ExplorePill("오늘 예약 가능", tone: .raised)
                                .padding(.top, 14)
                                .padding(.leading, 14)
                        }
                    }
                    .padding(.bottom, 4)

                    Text(specLine)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .lineLimit(1)
                    Text(space.title)
                        .dsTypography(DsType.headingL)
                        .foregroundStyle(DsColor.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                    ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                iconSize: 24,
                action: onFavorite
            )
            .padding(.top, 6)
            .padding(.trailing, 6)
        }
    }
}

struct SkeletonSpaceCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DsSkeleton(.box)
                .frame(maxWidth: .infinity)
                .frame(height: 180)
            DsSkeleton(.line).frame(width: 120, height: 12)
            DsSkeleton(.line).frame(width: 240, height: 12)
            DsSkeleton(.line).frame(width: 90, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}

struct SpaceDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DsSkeleton(.box)
                .frame(maxWidth: .infinity)
                .frame(height: 280)
            VStack(alignment: .leading, spacing: 12) {
                DsSkeleton(.line).frame(width: 90, height: 20)
                DsSkeleton(.line).frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24).padding(.trailing, 60)
                DsSkeleton(.line).frame(width: 140, height: 14)
                DsSkeleton(.box).frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
            }
            .padding(DsSpace.gutter)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}
