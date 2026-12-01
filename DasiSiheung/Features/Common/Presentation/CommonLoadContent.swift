import SwiftUI

// MARK: - Common Load Content

struct CommonLoadContent<T, Content: View>: View {
    private let state: CommonLoadState<T>
    private let failedTitle: String
    private let onRetry: (() -> Void)?
    private let content: (T) -> Content

    init(
        state: CommonLoadState<T>,
        failedTitle: String,
        onRetry: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (T) -> Content
    ) {
        self.state = state
        self.failedTitle = failedTitle
        self.onRetry = onRetry
        self.content = content
    }

    var body: some View {
        switch state {
        case .pending:
            EmptyView()
        case .skeleton:
            VStack(alignment: .leading, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        DsSkeleton(.box)
                            .frame(width: 40, height: 20)
                        skeletonLine(ratio: 0.8, height: 14)
                        skeletonLine(ratio: 0.3, height: 12)
                    }
                }
            }
            .padding(.vertical, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("불러오는 중")
        case .failed:
            DsErrorState(
                message: "잠시 뒤 다시 시도해 주세요.",
                title: failedTitle,
                onRetry: onRetry
            )
        case .loaded(let data):
            content(data)
        }
    }

    private func skeletonLine(ratio: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    DsSkeleton(.line)
                        .frame(width: proxy.size.width * ratio, height: height)
                }
            }
    }
}
