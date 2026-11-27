#if DEBUG
import SwiftUI

struct DemoAccount: Identifiable, Hashable, Sendable {
    var id: String { email }
    let email: String
    let name: String
    let role: AccountRole
    let description: String
    let details: String

    init(
        email: String,
        name: String,
        role: AccountRole,
        description: String,
        details: String = ""
    ) {
        self.email = email
        self.name = name
        self.role = role
        self.description = description
        self.details = details
    }
}

enum DemoAccounts {
    static let defaultPassword = "demo1234!"

    // MARK: - PROVIDER (공간 제공자)

    static let provider1 = DemoAccount(
        email: "provider1@demo.dasisiheung.com",
        name: "김정왕",
        role: .provider,
        description: "정왕역 앞 코너 상가 · 한국공학대 앞 쇼룸",
        details: "확정 예약 1건, 답글 대기 후기 1개"
    )

    static let provider2 = DemoAccount(
        email: "provider2@demo.dasisiheung.com",
        name: "박배곧",
        role: .provider,
        description: "배곧 카페거리 2층 갤러리 · 배곧 생명공원 앞 상가",
        details: "가격 제안 1건, 검토 중 신청 1건, 답글 대기 후기 1개"
    )

    static let provider3 = DemoAccount(
        email: "provider3@demo.dasisiheung.com",
        name: "이거북",
        role: .provider,
        description: "거북섬 마리나 전망 공간 · 창고형 공간(검수 대기)",
        details: "검토 중 신청 1건, 이용자와 1:1 대화"
    )

    // MARK: - USER / CREATOR (이용자 · 창작자)

    static let user1 = DemoAccount(
        email: "user1@demo.dasisiheung.com",
        name: "최팝업",
        role: .creator,
        description: "가격 제안 신청 1건, 찜 2곳",
        details: "지난 이용 후기 2개, 커뮤니티 모집 글"
    )

    static let user2 = DemoAccount(
        email: "user2@demo.dasisiheung.com",
        name: "정전시",
        role: .creator,
        description: "확정 예약 1건, 찜 1곳",
        details: "지난 이용 후기 1개, 커뮤니티 공간 글"
    )

    static let user3 = DemoAccount(
        email: "user3@demo.dasisiheung.com",
        name: "한클래스",
        role: .creator,
        description: "검토 중 신청 1건, 찜 1곳",
        details: "지난 이용 후기 1개, 커뮤니티 질문 글"
    )

    static let user4 = DemoAccount(
        email: "user4@demo.dasisiheung.com",
        name: "오체험",
        role: .creator,
        description: "검토 중 신청 1건, 제공자와 1:1 대화",
        details: "찜 1곳, 지난 이용 후기 1개, 댓글"
    )

    static let providers: [DemoAccount] = [provider1, provider2, provider3]
    static let users: [DemoAccount] = [user1, user2, user3, user4]
    static let all: [DemoAccount] = providers + users

    static func findByEmail(_ email: String) -> DemoAccount? {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return all.first { $0.email.caseInsensitiveCompare(trimmed) == .orderedSame }
    }
}

struct DemoAccountSelector: View {
    let currentEmail: String
    let isSubmitting: Bool
    let onEmail: (String) -> Void
    let onPassword: (String) -> Void

    var body: some View {
        let trimmedEmail = currentEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 6) {
            Text("시연 계정 빠른 선택 (TEST_ACCOUNTS.md)")
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.textSub)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    ForEach(DemoAccounts.all) { account in
                        let isSelected = account.email.caseInsensitiveCompare(trimmedEmail) == .orderedSame
                        let roleTag = account.role == .provider ? "제공자" : "이용자"
                        Button {
                            onEmail(account.email)
                            onPassword(DemoAccounts.defaultPassword)
                        } label: {
                            Text("\(account.name) (\(roleTag))")
                                .dsTypography(isSelected ? DsType.captionBold : DsType.caption)
                                .foregroundStyle(isSelected ? DsColor.pointText : DsColor.text)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: DsRadius.pill)
                                        .fill(isSelected ? DsColor.pointTint : DsColor.surfaceRaised)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: DsRadius.pill)
                                        .strokeBorder(
                                            isSelected ? DsColor.point : DsColor.line,
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(isSubmitting)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DemoAccountSummary: View {
    let email: String

    var body: some View {
        if let demo = DemoAccounts.findByEmail(email) {
            Text("선택된 시연 계정: \(demo.name) (\(demo.description))")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.pointText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
#endif
