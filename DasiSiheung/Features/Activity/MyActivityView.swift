import SwiftUI

struct MyActivityView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "내 활동",
                systemImage: "bookmark",
                description: Text("신청 내역, 찜한 공간, 작성한 후기를 한곳에서 확인합니다.")
            )
            .background(DsColor.bg)
            .navigationTitle("내 활동")
        }
    }
}
