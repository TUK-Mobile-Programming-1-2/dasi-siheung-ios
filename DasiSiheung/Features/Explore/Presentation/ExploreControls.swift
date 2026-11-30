import SwiftUI

extension Binding where Value == String {
    func limited(_ length: Int, digits: Bool = false) -> Self {
        Binding(
            get: { wrappedValue },
            set: { text in
                wrappedValue = (digits ? text.filter { ("0"..."9").contains(String($0)) } : text).limitedUTF16(length)
            })
    }
}

struct ExploreSearchPill: View {
    let placeholder: String
    let action: () -> Void

    init(placeholder: String, action: @escaping () -> Void) {
        self.placeholder = placeholder
        self.action = action
    }

    init(_ placeholder: String, action: @escaping () -> Void) {
        self.placeholder = placeholder
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                DsIcon(.search, size: 20, color: DsColor.text)
                Text(placeholder)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.textSub)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .accessibilityLabel(placeholder)
    }
}

struct ExploreDatePeopleBar: View {
    let period: RentalPeriod?
    let people: Int?
    let onTapDate: () -> Void
    let onClearDate: () -> Void
    let onTapPeople: () -> Void
    let onClearPeople: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    dateSegment
                    DsDivider()
                    peopleSegment
                }
            } else {
                HStack(spacing: 0) {
                    dateSegment
                    Rectangle()
                        .fill(DsColor.line)
                        .frame(width: 1, height: 20)
                    peopleSegment
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .background(DsColor.bg, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
    }

    private var dateSegment: some View {
        HStack(spacing: 0) {
            Button(action: onTapDate) {
                HStack(spacing: DsSpace.sm) {
                    DsIcon(.calendar, size: 16, color: period != nil ? DsColor.point : DsColor.textSub)
                    Text(period?.homeLabel ?? "날짜 선택")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(period != nil ? DsColor.text : DsColor.textSub)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 12)
                .padding(.trailing, period == nil ? 12 : 4)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            .accessibilityLabel(period.map { "이용 날짜 \($0.homeLabel)" } ?? "이용 날짜 선택")

            if period != nil {
                Button(action: onClearDate) {
                    DsIcon(.close, size: 14, color: DsColor.textSub)
                        .frame(width: 32, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("이용 날짜 초기화")
            }
        }
    }

    private var peopleSegment: some View {
        HStack(spacing: 0) {
            Button(action: onTapPeople) {
                HStack(spacing: DsSpace.sm) {
                    DsIcon(.person, size: 16, color: people != nil ? DsColor.point : DsColor.textSub)
                    Text(people.map { "\($0)명" } ?? "인원 선택")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(people != nil ? DsColor.text : DsColor.textSub)
                        .lineLimit(1)
                }
                .padding(.leading, 12)
                .padding(.trailing, people == nil ? 12 : 4)
                .frame(minHeight: 48)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            .accessibilityLabel(people.map { "이용 인원 \($0)명" } ?? "이용 인원 선택")

            if people != nil {
                Button(action: onClearPeople) {
                    DsIcon(.close, size: 14, color: DsColor.textSub)
                        .frame(width: 32, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("이용 인원 초기화")
            }
        }
    }
}

struct ExploreFilterButton: View {
    let count: Int
    let label: String
    let action: () -> Void

    init(count: Int, label: String = "필터", action: @escaping () -> Void) {
        self.count = count
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(DsColor.text)
                    .accessibilityHidden(true)
                Text(count > 0 ? "\(label) \(count)" : label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(1)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(height: 40)
            .background(DsColor.bg, in: Capsule())
            .overlay {
                Capsule().strokeBorder(DsColor.text, lineWidth: 1.5)
            }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
    }
}

struct ExploreSectionHead: View {
    let title: String
    let actionTitle: String?
    let actionIcon: String
    let onAction: (() -> Void)?

    init(
        title: String,
        actionTitle: String? = nil,
        actionIcon: String = "chevron.right",
        onAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.actionTitle = actionTitle
        self.actionIcon = actionIcon
        self.onAction = onAction
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle, let onAction {
                Button(action: onAction) {
                    HStack(spacing: 2) {
                        Text(actionTitle)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                        Image(systemName: actionIcon)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DsColor.textSub)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.field))
            }
        }
    }
}

struct ExploreRoundIconButton: View {
    let icon: DsIconName
    let label: String
    var raised = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DsIcon(icon, size: 22, color: DsColor.text)
                .frame(width: 48, height: 48)
                .background(raised ? DsColor.surfaceRaised : DsColor.surface, in: Circle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel(label)
    }
}
