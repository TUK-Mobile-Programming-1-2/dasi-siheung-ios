import SwiftUI

struct ReceivedRequestsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "받은 신청",
                systemImage: "tray.full",
                description: Text("창작자에게 받은 이용 신청과 가격 협의 내역이 여기에 표시됩니다.")
            )
            .background(DsColor.bg)
            .navigationTitle("받은 신청")
        }
    }
}
