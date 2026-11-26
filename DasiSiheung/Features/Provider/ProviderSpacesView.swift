import SwiftUI

struct ProviderSpacesView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "내 공간",
                systemImage: "building.2",
                description: Text("등록한 공간, 검수 상태, 공간 등록 마법사가 여기에 표시됩니다.")
            )
            .background(DsColor.bg)
            .navigationTitle("내 공간")
        }
    }
}
