import SwiftUI

struct ExplorePhoto: View {
    let url: URL?
    var body: some View {
        DsImage(url: url)
    }
}

struct PhotoViewer: View {
    let urls: [URL]
    @State var index: Int
    @Environment(\.dismiss) private var dismiss
    @State private var zoomed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(urls.indices, id: \.self) { i in
                    ZoomPhoto(url: urls[i], isZoomed: $zoomed)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .scrollDisabled(zoomed)
            .onChange(of: index) { _, _ in
                zoomed = false
            }

            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        DsIcon(.close, size: 22, color: .white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("사진 닫기")

                    Spacer()

                    if urls.count > 1 {
                        Text("\(index + 1) / \(urls.count)")
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.5), in: Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()

                Text(urls.count > 1 ? "옆으로 넘겨 다른 사진을 볼 수 있어요" : "두 번 탭하거나 두 손가락으로 벌려 확대해요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.bottom, 16)
            }
        }
    }
}

private struct ZoomPhoto: View {
    let url: URL
    @Binding var isZoomed: Bool
    @State private var scale = 1.0
    @GestureState private var magnify = 1.0
    @State private var offset = CGSize.zero
    @GestureState private var drag = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    Text("사진을 불러오지 못했어요")
                        .dsTypography(DsType.body)
                        .foregroundStyle(Color.white.opacity(0.8))
                default:
                    DsSpinner(size: 28, color: .white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(min(4, max(1, scale * magnify)))
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .gesture(
                MagnifyGesture().updating($magnify) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        scale = min(4, max(1, scale * value.magnification))
                        if scale <= 1 { offset = .zero }
                        isZoomed = scale > 1
                    }
            )
            .simultaneousGesture(
                DragGesture().updating($drag) { value, state, _ in
                    if scale > 1 { state = value.translation }
                }.onEnded { value in
                    let x = (scale - 1) * geo.size.width / 2
                    let y = (scale - 1) * geo.size.height / 2
                    offset = CGSize(
                        width: min(x, max(-x, offset.width + value.translation.width)),
                        height: min(y, max(-y, offset.height + value.translation.height)))
                }
            )
            .onTapGesture(count: 2) {
                scale = scale > 1 ? 1 : 2.5
                offset = .zero
                isZoomed = scale > 1
            }
        }.clipped()
    }
}
