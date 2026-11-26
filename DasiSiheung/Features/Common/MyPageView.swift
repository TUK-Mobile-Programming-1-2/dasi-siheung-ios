import SwiftUI

struct MyPageView: View {
    let role: AccountRole
    let onSwitchRole: () -> Void

    @State private var pingStatus: String = "미확인"
    @State private var isCheckingServer = false

    var body: some View {
        NavigationStack {
            List {
                Section("현재 역할") {
                    LabeledContent("모드", value: role.title)
                    Button("역할 선택 화면으로 이동", action: onSwitchRole)
                }

                Section("백엔드 연결 확인") {
                    LabeledContent("서버 상태", value: pingStatus)
                    Button {
                        Task { await checkServer() }
                    } label: {
                        HStack {
                            Text("운영 서버 Ping 테스트")
                            if isCheckingServer {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isCheckingServer)
                }

                Section("iOS 빌드 정보") {
                    LabeledContent("푸시 알림(FCM)", value: "제외됨")
                    LabeledContent("지도 엔진", value: "Apple MapKit")
                }
            }
            .navigationTitle("마이")
        }
    }

    @MainActor
    private func checkServer() async {
        isCheckingServer = true
        defer { isCheckingServer = false }
        do {
            let ok = try await APIClient.shared.ping()
            pingStatus = ok ? "연결됨 (200 OK)" : "실패"
        } catch {
            pingStatus = error.localizedDescription
        }
    }
}
