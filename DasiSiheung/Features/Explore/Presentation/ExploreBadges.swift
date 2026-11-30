import SwiftUI

struct ExploreStepProgress: View {
    let label: String
    let step: Int
    let total: Int

    init(label: String, step: Int, total: Int = 3) {
        self.label = label
        self.step = step
        self.total = total
    }

    private var ratio: CGFloat {
        let safeTotal = max(1, total)
        let clampedStep = min(max(0, step), safeTotal)
        return CGFloat(clampedStep) / CGFloat(safeTotal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(label)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(step)/\(total)")
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.pointText)
            }

            Capsule()
                .fill(DsColor.surface)
                .frame(maxWidth: .infinity)
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(DsColor.point)
                            .frame(width: proxy.size.width * ratio, height: 4)
                    }
                }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total)단계 중 \(step)단계, \(label)")
    }
}

enum ExploreStatusBadgeTone: Sendable {
    case point
    case danger
    case neutral
}

struct ExploreStatusBadge: View {
    let text: String
    let tone: ExploreStatusBadgeTone

    init(_ text: String, tone: ExploreStatusBadgeTone) {
        self.text = text
        self.tone = tone
    }

    private var colors: (background: Color, foreground: Color) {
        switch tone {
        case .point: return (DsColor.pointTint, DsColor.pointText)
        case .danger: return (DsColor.surface, DsColor.danger)
        case .neutral: return (DsColor.surface, DsColor.text)
        }
    }

    var body: some View {
        let spec = colors
        Text(text)
            .dsTypography(DsType.captionBold)
            .foregroundStyle(spec.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(spec.background, in: Capsule())
    }
}

enum ExplorePillTone: Sendable {
    case raised
    case shade
    case point
    case surface
}

struct ExplorePill: View {
    let text: String
    let tone: ExplorePillTone

    init(text: String, tone: ExplorePillTone) {
        self.text = text
        self.tone = tone
    }

    init(_ text: String, tone: ExplorePillTone) {
        self.text = text
        self.tone = tone
    }

    private var colors: (background: Color, foreground: Color, style: DsTextStyle) {
        switch tone {
        case .raised: (DsColor.surfaceRaised, DsColor.text, DsType.captionBold)
        case .shade: (DsColor.shade, DsColor.onMedia, DsType.captionStrong)
        case .point: (DsColor.point, DsColor.onPoint, DsType.captionBold)
        case .surface: (DsColor.surface, DsColor.textSub, DsType.captionStrong)
        }
    }

    var body: some View {
        let spec = colors
        Text(text)
            .dsTypography(spec.style)
            .foregroundStyle(spec.foreground)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(spec.background, in: Capsule())
    }
}

struct ExploreRemovableChip: View {
    let label: String
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 2) {
                Text(label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.bg)
                    .lineLimit(1)
                DsIcon(.close, size: 16, color: DsColor.bg)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 40)
            .background(DsColor.text, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel("\(label) 조건 빼기")
    }
}
