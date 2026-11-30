import SwiftUI

struct ChatMessageScrollView<ID: Hashable & Sendable, Content: View>: View {
    private enum ScrollTarget: Hashable { case bottom }

    let latestID: ID?
    let sentID: ID?
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var followsLatest = true

    var body: some View {
        ScrollViewReader { proxy in
            initiallyAnchoredScroll
                .onChange(of: latestID, initial: true) { previous, latest in
                    guard followsLatest || previous == latest, latest != nil else { return }
                    scrollToBottom(using: proxy, animated: previous != latest)
                }
                .onChange(of: sentID) { _, sent in
                    guard sent != nil else { return }
                    scrollToBottom(using: proxy, animated: true)
                }
        }
    }

    @ViewBuilder
    private var initiallyAnchoredScroll: some View {
        if #available(iOS 18.0, *) {
            messageScroll.defaultScrollAnchor(.bottom, for: .initialOffset)
        } else {
            messageScroll
        }
    }

    private var messageScroll: some View {
        ScrollView {
            VStack(spacing: 0) {
                content()
                Color.clear
                    .frame(height: 1)
                    .id(ScrollTarget.bottom)
                    .accessibilityHidden(true)
            }
            .onGeometryChange(for: Bool.self) { geometry in
                guard let viewport = geometry.bounds(of: .scrollView(axis: .vertical)) else { return true }
                return geometry.size.height - viewport.maxY <= 72
            } action: { nearBottom in
                followsLatest = nearBottom
            }
        }
    }

    private func scrollToBottom(using proxy: ScrollViewProxy, animated: Bool) {
        withAnimation(animated && !reduceMotion ? .easeOut(duration: 0.2) : nil) {
            proxy.scrollTo(ScrollTarget.bottom, anchor: .bottom)
        }
    }
}
