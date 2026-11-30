import SwiftUI

/// 스켈레톤 모양.
enum DsSkeletonShape: Sendable {
    case line
    case box
    case circle
}

/// 1.2초 주기로 반짝이는 스켈레톤 자리표시. 동작 줄이기(Reduce Motion) 시 애니메이션을 멈춘다.
struct DsSkeleton: View {
    let shape: DsSkeletonShape

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    init(_ shape: DsSkeletonShape = .line) {
        self.shape = shape
    }

    init(shape: DsSkeletonShape) {
        self.shape = shape
    }

    var body: some View {
        Group {
            if shape == .circle {
                Circle()
                    .fill(DsColor.skeleton)
                    .overlay(shimmerLayer)
                    .clipShape(Circle())
            } else {
                let rect = RoundedRectangle(cornerRadius: shape == .line ? DsRadius.pill : DsRadius.sm)
                rect
                    .fill(DsColor.skeleton)
                    .overlay(shimmerLayer)
                    .clipShape(rect)
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            startAnimationIfNeeded()
        }
        .onChange(of: reduceMotion) { _, newValue in
            if newValue {
                withAnimation(.linear(duration: 0)) {
                    phase = 0
                }
            } else {
                startAnimationIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var shimmerLayer: some View {
        if !reduceMotion {
            GeometryReader { proxy in
                let width = proxy.size.width
                LinearGradient(
                    colors: [.clear, DsColor.skeletonShine, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: width)
                .offset(x: -width + phase * 2 * width)
            }
            .allowsHitTesting(false)
        }
    }

    private func startAnimationIfNeeded() {
        guard !reduceMotion else {
            phase = 0
            return
        }
        phase = 0
        withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
            phase = 1
        }
    }
}

/// 스켈레톤 목록 행(원형 아바타 + 2줄).
struct DsSkeletonListRow: View {
    let avatar: CGFloat

    init(avatar: CGFloat = 48) {
        self.avatar = avatar
    }

    var body: some View {
        HStack(spacing: 12) {
            DsSkeleton(.circle)
                .frame(width: avatar, height: avatar)
            VStack(alignment: .leading, spacing: 8) {
                skeletonLine(ratio: 0.6)
                skeletonLine(ratio: 0.9)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    private func skeletonLine(ratio: CGFloat) -> some View {
        Color.clear
            .frame(height: 12)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    DsSkeleton(.line)
                        .frame(width: proxy.size.width * ratio, height: 12)
                }
            }
    }
}

/// 대화방을 불러오는 중 자리표시(아래 정렬 3개 말풍선).
struct DsChatSkeleton: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HStack {
                DsSkeleton(.box)
                    .frame(maxWidth: 230, minHeight: 56, maxHeight: 56)
                Spacer(minLength: 0)
            }
            HStack {
                Spacer(minLength: 0)
                DsSkeleton(.box)
                    .frame(maxWidth: 180, minHeight: 44, maxHeight: 44)
            }
            HStack {
                DsSkeleton(.box)
                    .frame(maxWidth: 230, minHeight: 56, maxHeight: 56)
                Spacer(minLength: 0)
            }
        }
        .padding(DsSpace.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}
