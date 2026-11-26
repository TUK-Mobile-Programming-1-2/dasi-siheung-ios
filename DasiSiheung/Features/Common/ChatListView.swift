import SwiftUI

struct ChatListView: View {
    let role: AccountRole

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "채팅",
                systemImage: "bubble.left.and.bubble.right",
                description: Text("\(role.title)의 1:1 대화 목록이 여기에 표시됩니다.")
            )
            .background(DsColor.bg)
            .navigationTitle("채팅")
        }
    }
}
