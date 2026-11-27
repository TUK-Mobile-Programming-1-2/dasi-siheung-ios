import SwiftUI

/// iOS 26/27 전용 Liquid Glass·스크롤 엣지·바 최소화 모디파이어를 iOS 17+ 타깃에서 안전하게 분기한다.
extension View {
    @ViewBuilder
    func dsStableTabBar() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.never)
        } else {
            self
        }
    }

    @ViewBuilder
    func dsScrollEdgeEffect(_ edges: Edge.Set = .all) -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.automatic, for: edges)
        } else {
            self
        }
    }

    @ViewBuilder
    func dsToolbarMinimizeOnScroll() -> some View {
        if #available(iOS 27.0, *) {
            self.toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
        } else {
            self
        }
    }

    @ViewBuilder
    func dsGlassCard(cornerRadius: CGFloat = DsRadius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
        }
    }

    @ViewBuilder
    func dsGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.regularMaterial, in: Capsule())
        }
    }
}
