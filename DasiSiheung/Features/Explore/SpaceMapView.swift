import MapKit
import SwiftUI

struct SpaceMapView: View {
    /// 시흥시청 일대 기본 중심 좌표
    private static let siheungCenter = CLLocationCoordinate2D(latitude: 37.3800, longitude: 126.8030)

    @State private var position: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: siheungCenter,
            span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
        )
    )

    var body: some View {
        Map(position: $position) {
            Marker("시흥시청 일대", coordinate: Self.siheungCenter)
                .tint(DsColor.point)
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .navigationTitle("공간 지도")
        .navigationBarTitleDisplayMode(.inline)
    }
}
