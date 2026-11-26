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
    @Environment(ExploreState.self) private var state
    @StateObject private var location = ExploreLocation()
    @State private var position = MapCameraPosition.region(ExploreMap.region(nil))
    @State private var center = ExploreMap.region(nil).center
    @State private var spaces: [SpaceSummaryDTO] = []
    @State private var selected: Int64?
    @State private var showPopup = false
    @State private var showFilter = false
    @State private var reload = 0
    @State private var loading = true
    @State private var error: String?
    private struct Query: Equatable {
        let filter: ExploreFilter
        let revision: Int
    }
    private var picked: SpaceSummaryDTO? { spaces.first { $0.id == selected } }
    private var preset: ExploreRegion? { state.filter.regions.count == 1 ? state.filter.regions.first : nil }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(spaces, id: \.id) { space in
                Annotation(space.title, coordinate: .init(latitude: space.latitude, longitude: space.longitude)) {
                    Button {
                        selected = space.id
                    } label: {
                        Text(ExploreFormat.priceMarkerText(space.dailyPrice)).font(.caption.bold()).padding(8)
                            .foregroundStyle(DsColor.text)
                            .background(selected == space.id ? DsColor.point : DsColor.surfaceRaised, in: Capsule())
                            .shadow(radius: 2)
                    }.accessibilityLabel("\(space.title), \(ExploreFormat.priceMarkerText(space.dailyPrice))")
                }
            }
        }.onMapCameraChange(frequency: .onEnd) { center = $0.region.center }
            .safeAreaInset(edge: .top) {
                VStack {
                    Picker(
                        "지역",
                        selection: Binding(
                            get: { preset },
                            set: { region in
                                state.filter.regions = Set([region].compactMap { $0 })
                                position = .region(ExploreMap.region(region))
                            })
                    ) {
                        Text("전체").tag(nil as ExploreRegion?)
                        ForEach(ExploreRegion.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                    }.pickerStyle(.segmented)
                    HStack {
                        Button("현 지도에서 검색") { reload += 1 }
                        Button {
                            location.request()
                        } label: {
                            Label("현재 위치", systemImage: "location")
                        }
                    }.buttonStyle(.bordered)
                }.padding(8).background(.regularMaterial)
            }
            .safeAreaInset(edge: .bottom) {
                VStack {
                    if loading {
                        ProgressView()
                    } else if let error {
                        Text(error)
                        Button("다시 시도") { reload += 1 }
                    } else if let picked {
                        Button {
                            showPopup = true
                        } label: {
                            SpaceRow(space: picked)
                        }.buttonStyle(.plain)
                    } else {
                        Text("지도에 표시할 공간이 없어요")
                    }
                }.padding().frame(maxWidth: .infinity).background(.regularMaterial)
            }
            .navigationTitle("공간 지도").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("필터") { showFilter = true } }
            .onAppear { position = .region(ExploreMap.region(preset)) }
            .onChange(of: preset) { _, value in position = .region(ExploreMap.region(value)) }
            .task(id: Query(filter: state.filter, revision: reload)) {
                loading = true
                error = nil
                do {
                    let result = try await state.api.search(state.filter, page: 0, size: 100)
                    try Task.checkCancellation()
                    spaces = Array(result.items.filter(ExploreMap.valid).prefix(100))
                    selected = ExploreMap.nearest(spaces, to: center)
                    loading = false
                } catch {
                    if !Task.isCancelled {
                        self.error = error.localizedDescription
                        loading = false
                    }
                }
            }
            .onReceive(location.$coordinate.compactMap { $0 }) { fix in
                position = .region(.init(center: fix.coordinate, latitudinalMeters: 1800, longitudinalMeters: 1800))
            }
            .onReceive(location.$error.compactMap { $0 }) { state.show($0) }
            .alert("위치 접근을 허용해 주세요", isPresented: $location.denied) {
                Button("설정 열기") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
                Button("닫기", role: .cancel) {}
            } message: {
                Text("설정에서 위치 접근을 허용하면 현재 위치로 이동할 수 있어요.")
            }
            .sheet(isPresented: $showFilter) { ExploreFilterSheet(initial: state.filter) }
            .sheet(isPresented: $showPopup) {
                if let picked {
                    VStack(alignment: .leading, spacing: 16) {
                        SpaceRow(space: picked)
                        Text(picked.address)
                        Button("공간 상세 보기") {
                            showPopup = false
                            state.push(.spaceDetail(picked.id))
                        }
                        .buttonStyle(.borderedProminent)
                    }.padding().presentationDetents([.medium])
                }
            }
    }
}
