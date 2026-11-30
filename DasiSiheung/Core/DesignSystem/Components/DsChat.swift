import SwiftUI

/// 대화방 날짜 구분 글자.
struct DsChatDateDivider: View {
    let date: String

    init(_ date: String) {
        self.date = date
    }

    init(date: String) {
        self.date = date
    }

    var body: some View {
        Text(date)
            .dsTypography(DsType.caption)
            .foregroundStyle(DsColor.textSub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}

/// 채팅 말풍선. 내 메시지는 오른쪽 주황, 상대 메시지는 왼쪽 회색.
struct DsChatBubble: View {
    let mine: Bool
    let text: String
    let time: String
    let read: Bool
    let hideBlankTime: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        mine: Bool,
        text: String,
        time: String,
        read: Bool = false,
        hideBlankTime: Bool = false
    ) {
        self.mine = mine
        self.text = text
        self.time = time
        self.read = read
        self.hideBlankTime = hideBlankTime
    }

    private var showTime: Bool {
        !hideBlankTime || !time.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var bubbleShape: UnevenRoundedRectangle {
        if mine {
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 18,
                bottomTrailingRadius: 4,
                topTrailingRadius: 18
            )
        } else {
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 4,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
        }
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                    bubbleBody
                    metadata
                }
                .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            } else {
                HStack(alignment: .bottom, spacing: 6) {
                    if mine {
                        Spacer(minLength: 32)
                        metadata
                        bubbleBody
                    } else {
                        bubbleBody
                        metadata
                        Spacer(minLength: 32)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mine ? "내 메시지" : "상대 메시지"), \(text), \(time)\(read ? ", 읽음" : "")")
    }

    @ViewBuilder
    private var metadata: some View {
        if (mine && read) || showTime {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(HStackLayout(spacing: 6))
                : AnyLayout(VStackLayout(alignment: mine ? .trailing : .leading, spacing: 0))
            layout {
                if mine && read {
                    Text("읽음")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.point)
                }
                if showTime {
                    Text(time)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .fixedSize()
        }
    }

    private var bubbleBody: some View {
        DsMaxWidthLayout(maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : 256) {
            Text(text)
                .dsTypography(DsType.body)
                .foregroundStyle(mine ? DsColor.onPoint : DsColor.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(mine ? DsColor.point : DsColor.surface, in: bubbleShape)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DsMaxWidthLayout: Layout {
    let maxWidth: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        return subview.sizeThatFits(clampedProposal(proposal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        subview.place(at: bounds.origin, proposal: clampedProposal(proposal))
    }

    private func clampedProposal(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let maxWidth else { return proposal }
        let width = proposal.width.map { min($0, maxWidth) } ?? maxWidth
        return ProposedViewSize(width: width, height: proposal.height)
    }
}

/// 대화방 상단 '이 공간에 대한 대화' 배너.
struct DsChatSpaceBanner: View {
    let title: String
    let thumbnailURL: URL?
    let onClick: (() -> Void)?

    init(title: String, thumbnailURL: URL? = nil, onClick: (() -> Void)? = nil) {
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.onClick = onClick
    }

    var body: some View {
        Group {
            if let onClick {
                Button(action: onClick) {
                    bannerContent
                }
                .buttonStyle(DsPressButtonStyle())
                .accessibilityHint("공간 상세 보기")
            } else {
                bannerContent
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 8)
    }

    private var bannerContent: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        return HStack(spacing: 12) {
            DsImage(url: thumbnailURL, cornerRadius: 8)
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text("이 공간에 대한 대화")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(title)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if onClick != nil {
                Text("공간 보기")
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.pointText)
                DsIcon(.chevronRight, size: 16, color: DsColor.textSub)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: shape)
        .contentShape(shape)
    }
}
