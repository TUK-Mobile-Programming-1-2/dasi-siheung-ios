import CoreLocation
import MapKit
import SwiftUI

enum ExploreMap {
    static func region(_ preset: ExploreRegion?) -> MKCoordinateRegion {
        let location: (Double, Double)
        switch preset {
        case .baegot: location = (37.3685, 126.7270)
        case .jeongwang: location = (37.3485, 126.7410)
        case .geobukseom: location = (37.3235, 126.6850)
        case nil: location = (37.3517, 126.7250)
        }
        let meters = preset == nil ? 14_000.0 : 3_500.0
        return MKCoordinateRegion(
            center: .init(latitude: location.0, longitude: location.1),
            latitudinalMeters: meters, longitudinalMeters: meters)
    }

    static func valid(_ space: SpaceSummaryDTO) -> Bool {
        (33...43).contains(space.latitude) && (124...132).contains(space.longitude)
    }

    static func nearest(_ spaces: [SpaceSummaryDTO], to center: CLLocationCoordinate2D) -> Int64? {
        let origin = CLLocation(latitude: center.latitude, longitude: center.longitude)
        func distance(_ space: SpaceSummaryDTO) -> Double {
            origin.distance(from: CLLocation(latitude: space.latitude, longitude: space.longitude))
        }
        return spaces.filter(valid).min { distance($0) < distance($1) }?.id
    }
}

private final class ExploreLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting = false
    @Published var coordinate: CLLocation?
    @Published var denied = false
    @Published var error: String?

    override init() {
        super.init()
        manager.delegate = self
    }

    func request() {
        waiting = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: locationManagerDidChangeAuthorization(manager)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waiting else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            waiting = false
            manager.requestLocation()
        case .denied, .restricted:
            waiting = false
            denied = true
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        coordinate = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        self.error = "현재 위치를 확인하지 못했어요"
    }
}

struct SpaceMapView: View {
    var focusSpaceID: Int64? = nil
    @Environment(ExploreState.self) private var state
    @StateObject private var location = ExploreLocation()
    @State private var position = MapCameraPosition.region(ExploreMap.region(nil))
    @State private var center = ExploreMap.region(nil).center
    @State private var spaces: [SpaceSummaryDTO] = []
    @State private var selected: Int64?
    @State private var showPopup = false
    @State private var popupDetail: SpaceDetailDTO?
    @State private var popupPhotoIndex = 0
    @State private var showFilter = false
    @State private var reload = 0
    @State private var loading = true
    @State private var error: String?
    @State private var hasMovedCamera = false
    @State private var suppressNextCameraMove = true

    private struct Query: Equatable {
        let filter: ExploreFilter
        let revision: Int
    }

    private var picked: SpaceSummaryDTO? { spaces.first { $0.id == selected } }
    private var preset: ExploreRegion? { state.filter.regions.count == 1 ? state.filter.regions.first : nil }

    var body: some View {
        VStack(spacing: 0) {
            topFilterStrip
            DsDivider()

            ZStack {
                Map(position: $position) {
                    UserAnnotation()
                    ForEach(spaces, id: \.id) { space in
                        Annotation(space.title, coordinate: .init(latitude: space.latitude, longitude: space.longitude)) {
                            let isSelected = selected == space.id
                            Button {
                                selected = space.id
                                suppressNextCameraMove = true
                                withAnimation {
                                    position = .region(.init(
                                        center: .init(latitude: space.latitude, longitude: space.longitude),
                                        latitudinalMeters: 2_200, longitudinalMeters: 2_200
                                    ))
                                }
                            } label: {
                                Text(ExploreFormat.priceMarkerText(space.dailyPrice))
                                    .dsTypography(DsType.captionBold)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(isSelected ? DsColor.onPoint : DsColor.text)
                                    .background(isSelected ? DsColor.point : DsColor.surfaceRaised, in: Capsule())
                                    .overlay {
                                        if !isSelected {
                                            Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                                        }
                                    }
                                    .shadow(color: Color.black.opacity(0.14), radius: 3, y: 1)
                            }
                            .accessibilityLabel("\(space.title), \(ExploreFormat.priceMarkerText(space.dailyPrice))")
                        }
                    }
                }
                .onMapCameraChange(frequency: .onEnd) { context in
                    center = context.region.center
                    if suppressNextCameraMove {
                        suppressNextCameraMove = false
                    } else {
                        hasMovedCamera = true
                    }
                }

                VStack(spacing: 0) {
                    floatingTopBar
                    Spacer()
                    floatingBottomArea
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 12)
            }
        }
        .background(DsColor.bg)
        .navigationTitle("시흥시 공간 지도")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            suppressNextCameraMove = true
            position = .region(ExploreMap.region(preset))
        }
        .onChange(of: preset) { _, value in
            suppressNextCameraMove = true
            position = .region(ExploreMap.region(value))
        }
        .task(id: Query(filter: state.filter, revision: reload)) {
            loading = true
            error = nil
            hasMovedCamera = false
            do {
                let result = try await state.api.search(state.filter, page: 0, size: 100)
                try Task.checkCancellation()
                var items = Array(result.items.filter(ExploreMap.valid).prefix(100))
                if let focusSpaceID {
                    if let target = items.first(where: { $0.id == focusSpaceID }) {
                        selected = target.id
                        suppressNextCameraMove = true
                        position = .region(.init(
                            center: .init(latitude: target.latitude, longitude: target.longitude),
                            latitudinalMeters: 2_200, longitudinalMeters: 2_200
                        ))
                    } else if let detail = try? await state.api.send(Endpoints.space(id: focusSpaceID)),
                              (33...43).contains(detail.latitude),
                              (124...132).contains(detail.longitude) {
                        let summary = SpaceSummaryDTO(
                            id: detail.id, title: detail.title, region: detail.region,
                            address: detail.address, thumbnailUrl: detail.photos.first?.url,
                            dailyPrice: detail.dailyPrice, areaSqm: detail.areaSqm,
                            commercialTheme: detail.commercialTheme, activityTypes: detail.activityTypes,
                            latitude: detail.latitude, longitude: detail.longitude,
                            maxCapacity: detail.maxCapacity, priceNegotiable: detail.priceNegotiable,
                            favoriteCount: detail.favoriteCount, reviewCount: detail.reviewCount,
                            ratingAverage: detail.ratingAverage
                        )
                        items.insert(summary, at: 0)
                        selected = detail.id
                        suppressNextCameraMove = true
                        position = .region(.init(
                            center: .init(latitude: detail.latitude, longitude: detail.longitude),
                            latitudinalMeters: 2_200, longitudinalMeters: 2_200
                        ))
                    }
                }
                spaces = items
                if selected == nil {
                    selected = ExploreMap.nearest(spaces, to: center)
                }
                loading = false
            } catch {
                if !Task.isCancelled {
                    self.error = error.localizedDescription
                    loading = false
                }
            }
        }
        .task(id: showPopup ? selected : nil) {
            guard showPopup, let picked else {
                popupDetail = nil
                return
            }
            popupPhotoIndex = 0
            popupDetail = try? await state.api.send(Endpoints.space(id: picked.id))
        }
        .onReceive(location.$coordinate.compactMap { $0 }) { fix in
            suppressNextCameraMove = true
            position = .region(.init(center: fix.coordinate, latitudinalMeters: 1800, longitudinalMeters: 1800))
        }
        .onReceive(location.$error.compactMap { $0 }) { state.show($0, tone: .error) }
        .alert("위치 접근을 허용해 주세요", isPresented: $location.denied) {
            Button("설정 열기") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
            Button("닫기", role: .cancel) {}
        } message: {
            Text("설정에서 위치 접근을 허용하면 현재 위치로 이동할 수 있어요.")
        }
        .sheet(isPresented: $showFilter) { ExploreFilterSheet(initial: state.filter) }
        .sheet(isPresented: $showPopup) {
            if let picked {
                popupSheet(for: picked)
            }
        }
    }

    private var topFilterStrip: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ExploreSearchPill("공간명, 활동 목적 검색") {
                    state.push(.search)
                }
                ExploreRoundIconButton(icon: .list, label: "목록으로 보기") {
                    state.push(.list)
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    ExploreFilterButton(count: state.filter.activeCount) {
                        showFilter = true
                    }

                    DsChip("시흥시 전체", selected: state.filter.regions.isEmpty) {
                        state.filter.regions = []
                        suppressNextCameraMove = true
                        position = .region(ExploreMap.region(nil))
                    }

                    ForEach(ExploreRegion.allCases, id: \.self) { region in
                        DsChip(region.label, selected: preset == region) {
                            state.filter.regions = [region]
                            suppressNextCameraMove = true
                            position = .region(ExploreMap.region(region))
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.bottom, 10)
            }
        }
        .background(DsColor.bg)
    }

    private var floatingTopBar: some View {
        HStack(spacing: 8) {
            if !loading && error == nil {
                HStack(spacing: 6) {
                    DsIcon(.pin, size: 14, color: DsColor.point)
                    Text(spaces.isEmpty ? "조건에 맞는 공간이 없어요" : "공간 \(spaces.count)곳")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.text)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(DsColor.surfaceRaised, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
            }

            Spacer()

            if hasMovedCamera {
                Button {
                    hasMovedCamera = false
                    reload += 1
                } label: {
                    HStack(spacing: 6) {
                        DsIcon(.search, size: 14, color: DsColor.bg)
                        Text("현 지도에서 검색")
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.bg)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(DsColor.text, in: Capsule())
                    .shadow(color: Color.black.opacity(0.16), radius: 6, y: 2)
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
            }
        }
    }

    private var hasPreviewCard: Bool {
        loading || error != nil || picked != nil
    }

    private var floatingBottomArea: some View {
        VStack(alignment: .trailing, spacing: 12) {
            DsIconButton(.gps, accessibilityLabel: "현재 위치", tint: DsColor.text, iconSize: 22) {
                location.request()
            }
            .background(DsColor.surfaceRaised, in: Circle())
            .overlay {
                Circle().strokeBorder(DsColor.line, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.14), radius: 6, y: 2)

            if hasPreviewCard {
                previewCard
            }
        }
    }

    private var previewCard: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        return Group {
            if loading {
                HStack(spacing: 10) {
                    DsSpinner(size: 20, color: DsColor.point)
                    Text("주변 공간을 찾는 중")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
            } else if let error {
                HStack(spacing: 12) {
                    Text(error)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    DsCompactButton("다시 시도", style: .secondary) {
                        reload += 1
                    }
                }
                .padding(12)
            } else if let picked {
                Button {
                    showPopup = true
                } label: {
                    HStack(spacing: 12) {
                        DsImage(url: ExploreFormat.media(picked.thumbnailUrl), cornerRadius: DsRadius.sm)
                            .frame(width: 88, height: 88)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(
                                    picked.areaSqm > 0
                                        ? "\(ExploreRegion(server: picked.region).label) · \(picked.areaSqm)㎡"
                                        : ExploreRegion(server: picked.region).label
                                )
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                ExploreRatingRow(rating: picked.ratingAverage, count: picked.reviewCount)
                            }
                            Text(picked.title)
                                .dsTypography(DsType.heading)
                                .foregroundStyle(DsColor.text)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ExplorePriceText(dailyPrice: picked.dailyPrice, large: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        DsIcon(.chevronRight, size: 16, color: DsColor.textSub)
                    }
                    .padding(12)
                    .contentShape(shape)
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
            }
        }
        .frame(maxWidth: .infinity)
        .background(DsColor.surfaceRaised, in: shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 4)
    }

    private func popupSheet(for space: SpaceSummaryDTO) -> some View {
        let activities = space.activityTypes.compactMap(ExploreActivity.init(rawValue:))
        let detailPhotos = popupDetail?.id == space.id
            ? popupDetail!.photos.sorted { $0.sortOrder < $1.sortOrder }.compactMap { ExploreFormat.media($0.url) }
            : []
        let photos = detailPhotos.isEmpty
            ? [ExploreFormat.media(space.thumbnailUrl)].compactMap { $0 }
            : Array(detailPhotos.prefix(5))

        return DsBottomSheet {
            VStack(alignment: .leading, spacing: 14) {
                if photos.count > 1 {
                    ZStack(alignment: .bottomTrailing) {
                        TabView(selection: $popupPhotoIndex) {
                            ForEach(photos.indices, id: \.self) { index in
                                DsImage(url: photos[index], cornerRadius: DsRadius.card)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 160)
                                    .tag(index)
                            }
                        }
                        .frame(height: 160)
                        .tabViewStyle(.page(indexDisplayMode: .never))

                        ExplorePill("\(popupPhotoIndex + 1) / \(photos.count)", tone: .shade)
                            .padding(12)
                    }
                } else {
                    DsImage(url: photos.first, cornerRadius: DsRadius.card)
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                }

                if !activities.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(activities, id: \.self) { activity in
                                ExplorePill(activity.shortLabel, tone: .surface)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(space.title)
                        .dsTypography(DsType.title)
                        .foregroundStyle(DsColor.text)
                    HStack(spacing: 6) {
                        ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount, starSize: 14)
                        if !space.address.trimmed.isEmpty {
                            Text("· \(space.address)")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                        }
                    }
                }

                HStack(spacing: 8) {
                    factBox(label: "면적", value: space.areaSqm > 0 ? "\(space.areaSqm)㎡" : "-")
                    factBox(
                        label: "수용 인원",
                        value: (space.maxCapacity ?? 0) > 0 ? "최대 \(space.maxCapacity!)명" : "정보 없음"
                    )
                    factBox(label: "지역", value: ExploreRegion(server: space.region).label)
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("등록 요금")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    DsPrimaryButton("상세 보기") {
                        showPopup = false
                        state.push(.spaceDetail(space.id))
                    }
                    .frame(maxWidth: 200)
                }
            }
        }
        .tint(DsColor.text)
    }

    private func factBox(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(value)
                .dsTypography(DsType.bodyStrong)
                .foregroundStyle(DsColor.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}
