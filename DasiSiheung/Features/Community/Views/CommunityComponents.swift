import SwiftUI
import UIKit

/// 꼬리표 알약(`tag`, 분류, 작성자 등).
struct CommunityPostTag: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .dsTypography(DsType.captionStrong)
            .foregroundStyle(DsColor.textSub)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(DsColor.surface, in: Capsule())
    }
}

/// 이름 첫 글자 원형 아바타.
struct CommunityInitialAvatar: View {
    let name: String
    let size: CGFloat
    let highlighted: Bool

    init(name: String, size: CGFloat, highlighted: Bool) {
        self.name = name
        self.size = size
        self.highlighted = highlighted
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(highlighted ? DsColor.pointTint : DsColor.surface)
            Text(String(name.prefix(1)))
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(highlighted ? DsColor.pointText : DsColor.textSub)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 회색 안내 줄(직접 협의 안내 등).
struct CommunityInfoNote: View {
    let text: String
    let icon: DsIconName

    init(text: String, icon: DsIconName = .info) {
        self.text = text
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: DsSpace.sm) {
            DsIcon(icon, size: 16, color: DsColor.textSub)
            Text(text)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

enum CommunityWriteFABStyle: Sendable {
    case dark
    case point
}

/// 동네생활 글쓰기 플로팅 버튼. 스크롤 시 아이콘 원으로 축소된다.
struct CommunityWriteFAB: View {
    let style: CommunityWriteFABStyle
    let expanded: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDark: Bool { style == .dark }
    private var height: CGFloat { isDark ? 48 : 52 }
    private var iconSize: CGFloat { isDark ? 18 : 20 }
    private var background: Color { isDark ? DsColor.text : DsColor.point }
    private var foreground: Color { isDark ? DsColor.bg : DsColor.onPoint }

    var body: some View {
        Button(action: action) {
            HStack(spacing: expanded ? 6 : 0) {
                DsIcon(isDark ? .pencil : .edit, size: iconSize, color: foreground)
                if expanded {
                    Text("글쓰기")
                        .dsTypography(isDark ? DsType.labelBold : DsType.heading)
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                }
            }
            .padding(.leading, expanded ? 18 : (height - iconSize) / 2)
            .padding(.trailing, expanded ? (isDark ? 20 : 18) : (height - iconSize) / 2)
            .frame(height: height)
            .background(background, in: Capsule())
            .compositingGroup()
            .shadow(color: Color.black.opacity(0.12), radius: 6, x: 0, y: 2)
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel("글쓰기")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: expanded)
    }
}

/// 뷰어에서 띄울 수 있는 사진(원격 URL 또는 로컬 데이터).
enum CommunityViewerPhoto: Identifiable, Hashable, Sendable {
    case remote(URL)
    case local(id: UUID, data: Data)

    var id: String {
        switch self {
        case .remote(let url): return "remote-\(url.absoluteString)"
        case .local(let id, _): return "local-\(id.uuidString)"
        }
    }
}

/// 전체 화면 사진 뷰어.
struct CommunityPhotoViewer: View {
    let photos: [CommunityViewerPhoto]
    let startIndex: Int
    let onDismiss: () -> Void

    @State private var currentIndex: Int

    init(photos: [CommunityViewerPhoto], startIndex: Int, onDismiss: @escaping () -> Void) {
        self.photos = photos
        self.startIndex = startIndex
        self.onDismiss = onDismiss
        let clamped = photos.isEmpty ? 0 : min(max(0, startIndex), photos.count - 1)
        self._currentIndex = State(initialValue: clamped)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if !photos.isEmpty {
                TabView(selection: $currentIndex) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { index, photo in
                        photoView(photo, index: index)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onDismiss()
                            }
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }

            HStack {
                DsIconButton(.close, accessibilityLabel: "닫기", tint: .white) {
                    onDismiss()
                }
                Spacer()
                if photos.count > 1 {
                    Text("\(currentIndex + 1) / \(photos.count)")
                        .dsTypography(DsType.label)
                        .foregroundStyle(Color.white)
                        .padding(.trailing, DsSpace.gutter)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func photoView(_ photo: CommunityViewerPhoto, index: Int) -> some View {
        switch photo {
        case .remote(let url):
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                case .failure:
                    VStack(spacing: 8) {
                        DsIcon(.image, size: 32, color: .white.opacity(0.7))
                        Text("이미지를 불러오지 못했어요")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                default:
                    DsSpinner(size: 28, color: .white, lineWidth: 2)
                }
            }
            .accessibilityLabel("사진 \(index + 1)/\(photos.count)")
        case .local(_, let data):
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("사진 \(index + 1)/\(photos.count)")
            } else {
                DsIcon(.image, size: 32, color: .white.opacity(0.7))
            }
        }
    }
}
