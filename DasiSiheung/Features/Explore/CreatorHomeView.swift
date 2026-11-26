import SwiftUI

struct CreatorHomeView: View {
    @State private var searchText = ""
    @State private var showMap = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DsSpace.gutter) {
                    VStack(alignment: .leading, spacing: DsSpace.xs) {
                        Text("어떤 공간을 찾고 있나요?")
                            .font(.title2.bold())
                            .foregroundStyle(DsColor.text)
                        Text("시흥 곳곳의 빈 상가에서 팝업·전시·체험을 시작해보세요.")
                            .font(.subheadline)
                            .foregroundStyle(DsColor.textSub)
                    }

                    Button {
                        showMap = true
                    } label: {
                        HStack {
                            Image(systemName: "map.fill")
                                .foregroundStyle(DsColor.point)
                            Text("지도에서 시흥 공간 보기 (MapKit)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DsColor.text)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DsColor.textSub)
                        }
                        .padding(DsSpace.gutter)
                        .background(DsColor.pointTint)
                        .clipShape(RoundedRectangle(cornerRadius: DsRadius.md))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: DsSpace.sm) {
                        Text("카테고리")
                            .font(.headline)
                            .foregroundStyle(DsColor.text)
                        Text("전시 · 공방 · 촬영 · 모임 · 강연 · 파티 · 야외 · 전체 지도")
                            .font(.footnote)
                            .foregroundStyle(DsColor.textSub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DsSpace.gutter)
                    .background(DsColor.surface)
                    .clipShape(RoundedRectangle(cornerRadius: DsRadius.md))
                }
                .padding(DsSpace.gutter)
            }
            .background(DsColor.bg)
            .navigationTitle("다시, 시흥")
            .searchable(text: $searchText, prompt: "지역, 공간명, 활동 검색")
            .navigationDestination(isPresented: $showMap) {
                SpaceMapView()
            }
        }
    }
}
