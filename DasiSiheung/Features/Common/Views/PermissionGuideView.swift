import SwiftUI
import UIKit

struct PermissionGuideItem: Equatable, Sendable {
    let title: String
    let description: String
}

enum PermissionGuideContent {
    static let screenTitle = "권한 설정 안내"
    static let heading = "앱에서 사용하는 접근 권한"
    static let subtitle = "다시, 시흥은 꼭 필요한 선택 권한만 요청해요. iOS 설정 앱에서 언제든 바꿀 수 있어요."
    static let items: [PermissionGuideItem] = [
        PermissionGuideItem(
            title: "위치 (선택)",
            description: "내 주변 빈 상가를 Apple 지도에서 표시할 때 사용해요. 허용하지 않아도 지역 필터와 지도 이동으로 시흥시 공간을 찾아볼 수 있어요."
        ),
        PermissionGuideItem(
            title: "사진·파일 (전체 보관함 권한 없음)",
            description: "전체 사진 보관함 접근 권한을 요청하지 않아요. 프로필, 문의, 커뮤니티 글쓰기, 증빙 첨부 시 iOS 시스템 선택기에서 고른 항목만 불러와요."
        ),
    ]
}

/// COM-03 접근 권한 안내. 위치 권한이 꺼져 있을 때 안내하며 권한 없이도 지역 필터와 지도로 탐색할 수 있다.
struct PermissionGuideView: View {
    private let onBack: () -> Void
    private let onBrowseWithout: () -> Void

    @Environment(\.openURL) private var openURL

    init(
        onBack: @escaping () -> Void,
        onBrowseWithout: @escaping () -> Void
    ) {
        self.onBack = onBack
        self.onBrowseWithout = onBrowseWithout
    }

    var body: some View {
        DsSubScreen(
            title: PermissionGuideContent.screenTitle,
            onBack: onBack,
            bottomBar: {
                DsButton("설정으로 이동", style: .primary) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                DsButton("권한 없이 둘러보기", style: .ghost, action: onBrowseWithout)
            }
        ) {
            Spacer().frame(height: 24)
            Text(PermissionGuideContent.heading)
                .dsTypography(DsType.titleL)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)
            Spacer().frame(height: 8)
            Text(PermissionGuideContent.subtitle)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 20)

            ForEach(Array(PermissionGuideContent.items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Spacer().frame(height: 12)
                }
                DsInfoBox {
                    Text(item.title)
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    Text(item.description)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
                .accessibilityElement(children: .combine)
            }

            Spacer().frame(height: 16)
        }
    }
}
