import SwiftUI

struct ExploreNotFoundFailure: LocalizedError {
    let title: String
    let message: String
    var errorDescription: String? { message }
}

enum ExploreThemeLabel {
    static func label(for code: String?) -> String? {
        switch code {
        case "FOOD_ALLEY": return "먹자골목"
        case "CHICKEN_ALLEY": return "치킨골목"
        case "CAFE_STREET": return "카페거리"
        case "CAMPUS_TOWN": return "대학가"
        case "WATERFRONT": return "수변 관광지"
        case "RESIDENTIAL": return "주거 밀집 상권"
        case "INDUSTRIAL": return "산업단지 배후 상권"
        default: return nil
        }
    }
}

struct RemoteExploreContent<Value, Skeleton: View, Content: View>: View {
    let load: () async throws -> Value
    @ViewBuilder let skeleton: () -> Skeleton
    @ViewBuilder let content: (Value) -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var value: Value?
    @State private var error: String?
    @State private var notFound: ExploreNotFoundFailure?
    @State private var attempt = 0

    init(
        load: @escaping () async throws -> Value,
        @ViewBuilder skeleton: @escaping () -> Skeleton,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.load = load
        self.skeleton = skeleton
        self.content = content
    }

    var body: some View {
        Group {
            if let value {
                content(value)
            } else if let notFound {
                DsNotFoundScreen(
                    topTitle: "",
                    onBack: { dismiss() },
                    title: notFound.title,
                    message: notFound.message
                )
            } else if let error {
                DsErrorState(message: error, onRetry: { attempt += 1 })
                    .padding(.horizontal, DsSpace.gutter)
            } else if Skeleton.self != EmptyView.self {
                skeleton()
            } else {
                VStack {
                    Spacer(minLength: 24)
                    DsSpinner(size: 28, color: DsColor.point)
                        .accessibilityLabel("불러오는 중")
                    Spacer(minLength: 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .task(id: attempt) {
            guard value == nil else { return }
            error = nil
            notFound = nil
            do {
                let result = try await load()
                try Task.checkCancellation()
                value = result
            } catch let failure as ExploreNotFoundFailure {
                if !Task.isCancelled { self.notFound = failure }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

extension RemoteExploreContent where Skeleton == EmptyView {
    init(
        load: @escaping () async throws -> Value,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.init(load: load, skeleton: { EmptyView() }, content: content)
    }
}
