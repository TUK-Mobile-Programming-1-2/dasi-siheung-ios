import SwiftUI

struct CommunityFeedView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "동네생활",
                systemImage: "newspaper",
                description: Text("시흥 창작자와 공간 제공자의 소식·후기가 여기에 표시됩니다.")
            )
            .background(DsColor.bg)
            .navigationTitle("동네생활")
        }
    }
}
