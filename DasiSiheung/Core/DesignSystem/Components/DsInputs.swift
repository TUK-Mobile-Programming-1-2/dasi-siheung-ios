import SwiftUI
import UIKit

/// v3/TextField (740:920). 포커스 시 surface 배경 + 1.5pt text 테두리.
struct DsTextField<Trailing: View>: View {
    private let label: String
    @Binding private var text: String
    private let placeholder: String
    private let error: String?
    private let helper: String?
    private let hasErrorBorder: Bool
    private let enabled: Bool
    private let isSecure: Bool
    private let keyboardType: UIKeyboardType
    private let textContentType: UITextContentType?
    private let autocapitalization: TextInputAutocapitalization
    private let submitLabel: SubmitLabel
    private let onFocusChange: ((Bool) -> Void)?
    private let onSubmit: (() -> Void)?
    private let trailing: Trailing

    @FocusState private var isFocused: Bool

    init(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        error: String? = nil,
        helper: String? = nil,
        errorBorder: Bool? = nil,
        enabled: Bool = true,
        isSecure: Bool = false,
        keyboardType: UIKeyboardType = .default,
        textContentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .never,
        submitLabel: SubmitLabel = .done,
        onFocusChange: ((Bool) -> Void)? = nil,
        onSubmit: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.label = label
        self._text = text
        self.placeholder = placeholder
        self.error = error
        self.helper = helper
        self.hasErrorBorder = errorBorder ?? (error != nil)
        self.enabled = enabled
        self.isSecure = isSecure
        self.keyboardType = keyboardType
        self.textContentType = textContentType
        self.autocapitalization = autocapitalization
        self.submitLabel = submitLabel
        self.onFocusChange = onFocusChange
        self.onSubmit = onSubmit
        self.trailing = trailing()
    }

    private var borderColor: Color {
        if hasErrorBorder { return DsColor.danger }
        if isFocused { return DsColor.text }
        return DsColor.lineStrong
    }

    private var borderWidth: CGFloat {
        (isFocused || hasErrorBorder) ? 1.5 : 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty {
                Text(label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)
            }

            HStack(spacing: DsSpace.sm) {
                inputControl
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.text)
                    .tint(DsColor.point)
                    .keyboardType(keyboardType)
                    .textContentType(textContentType)
                    .textInputAutocapitalization(autocapitalization)
                    .submitLabel(submitLabel)
                    .focused($isFocused)
                    .disabled(!enabled)
                    .onSubmit { onSubmit?() }
                    .accessibilityLabel(label)
                    .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.leading, DsSpace.gutter)
            .padding(.trailing, Trailing.self == EmptyView.self ? DsSpace.gutter : DsSpace.sm)
            .frame(minHeight: 52)
            .background(isFocused ? DsColor.surface : DsColor.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: DsRadius.sm)
                    .strokeBorder(borderColor, lineWidth: borderWidth)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if enabled { isFocused = true }
            }

            if let error {
                Text(error)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.danger)
            } else if let helper {
                Text("✓ \(helper)")
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.success)
            }
        }
        .onChange(of: isFocused) { _, newValue in
            onFocusChange?(newValue)
        }
    }

    @ViewBuilder
    private var inputControl: some View {
        let prompt = Text(placeholder)
            .foregroundColor(DsColor.textSub)

        if isSecure {
            SecureField("", text: $text, prompt: prompt)
        } else {
            TextField("", text: $text, prompt: prompt)
        }
    }
}

extension DsTextField where Trailing == EmptyView {
    init(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        error: String? = nil,
        helper: String? = nil,
        errorBorder: Bool? = nil,
        enabled: Bool = true,
        isSecure: Bool = false,
        keyboardType: UIKeyboardType = .default,
        textContentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .never,
        submitLabel: SubmitLabel = .done,
        onFocusChange: ((Bool) -> Void)? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.init(
            label,
            text: text,
            placeholder: placeholder,
            error: error,
            helper: helper,
            errorBorder: errorBorder,
            enabled: enabled,
            isSecure: isSecure,
            keyboardType: keyboardType,
            textContentType: textContentType,
            autocapitalization: autocapitalization,
            submitLabel: submitLabel,
            onFocusChange: onFocusChange,
            onSubmit: onSubmit
        ) {
            EmptyView()
        }
    }
}

/// v3/TextField (공용 입력란). 여러 줄 입력 지원.
struct DsInputField<Trailing: View>: View {
    @Binding private var text: String
    private let label: String?
    private let placeholder: String
    private let helper: String?
    private let helperColor: Color
    private let isError: Bool
    private let singleLine: Bool
    private let minHeight: CGFloat
    private let enabled: Bool
    private let isSecure: Bool
    private let keyboardType: UIKeyboardType
    private let trailing: Trailing

    @FocusState private var isFocused: Bool

    init(
        text: Binding<String>,
        label: String? = nil,
        placeholder: String = "",
        helper: String? = nil,
        helperColor: Color = DsColor.textSub,
        isError: Bool = false,
        singleLine: Bool = true,
        minHeight: CGFloat = 52,
        enabled: Bool = true,
        isSecure: Bool = false,
        keyboardType: UIKeyboardType = .default,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self._text = text
        self.label = label
        self.placeholder = placeholder
        self.helper = helper
        self.helperColor = helperColor
        self.isError = isError
        self.singleLine = singleLine
        self.minHeight = minHeight
        self.enabled = enabled
        self.isSecure = isSecure
        self.keyboardType = keyboardType
        self.trailing = trailing()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label {
                Text(label)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Spacer().frame(height: DsSpace.sm)
            }

            HStack(alignment: singleLine ? .center : .top, spacing: DsSpace.sm) {
                inputControl
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.text)
                    .tint(DsColor.point)
                    .keyboardType(keyboardType)
                    .focused($isFocused)
                    .disabled(!enabled)
                    .accessibilityLabel(label ?? placeholder)
                    .frame(maxWidth: .infinity, alignment: .leading)

                trailing
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.vertical, 14)
            .frame(minHeight: minHeight, alignment: singleLine ? .center : .top)
            .background(DsColor.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: DsRadius.sm)
                    .strokeBorder(isError ? DsColor.danger : DsColor.lineStrong, lineWidth: 1)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if enabled { isFocused = true }
            }

            if let helper {
                Spacer().frame(height: 6)
                Text(helper)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(isError ? DsColor.danger : helperColor)
            }
        }
    }

    @ViewBuilder
    private var inputControl: some View {
        let prompt = Text(placeholder)
            .foregroundColor(DsColor.textSub)

        if isSecure {
            SecureField("", text: $text, prompt: prompt)
        } else if singleLine {
            TextField("", text: $text, prompt: prompt)
        } else {
            TextField("", text: $text, prompt: prompt, axis: .vertical)
        }
    }
}

extension DsInputField where Trailing == EmptyView {
    init(
        text: Binding<String>,
        label: String? = nil,
        placeholder: String = "",
        helper: String? = nil,
        helperColor: Color = DsColor.textSub,
        isError: Bool = false,
        singleLine: Bool = true,
        minHeight: CGFloat = 52,
        enabled: Bool = true,
        isSecure: Bool = false,
        keyboardType: UIKeyboardType = .default
    ) {
        self.init(
            text: text,
            label: label,
            placeholder: placeholder,
            helper: helper,
            helperColor: helperColor,
            isError: isError,
            singleLine: singleLine,
            minHeight: minHeight,
            enabled: enabled,
            isSecure: isSecure,
            keyboardType: keyboardType
        ) {
            EmptyView()
        }
    }
}

/// v3/Segmented (857:40517).
struct DsSegmented: View {
    private let options: [String]
    private let selected: Int
    private let onSelect: (Int) -> Void

    init(
        options: [String],
        selected: Int,
        onSelect: @escaping (Int) -> Void
    ) {
        self.options = options
        self.selected = selected
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(spacing: DsSpace.xs) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                let isSelected = index == selected
                Button {
                    onSelect(index)
                } label: {
                    Text(option)
                        .dsTypography(DsType.label)
                        .foregroundStyle(isSelected ? DsColor.bg : DsColor.textSub)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(isSelected ? DsColor.text : DsColor.surface)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(DsSpace.xs)
        .background(DsColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}

/// 설정 화면 모드처럼 하나만 고르는 세그먼트.
struct DsPillSegmented: View {
    private let options: [String]
    private let selectedIndex: Int
    private let track: Color
    private let onSelect: (Int) -> Void

    init(
        options: [String],
        selectedIndex: Int,
        track: Color = DsColor.surface,
        onSelect: @escaping (Int) -> Void
    ) {
        self.options = options
        self.selectedIndex = selectedIndex
        self.track = track
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(spacing: DsSpace.xs) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                let isSelected = index == selectedIndex
                Button {
                    onSelect(index)
                } label: {
                    Text(option)
                        .dsTypography(DsType.label)
                        .foregroundStyle(isSelected ? DsColor.bg : DsColor.text)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? DsColor.text : Color.clear)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(DsSpace.xs)
        .background(track)
        .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
    }
}

/// v3/Chip. 시각 높이 40, 터치 영역 최소 44pt 알약.
struct DsChip: View {
    private let label: String
    private let selected: Bool
    private let action: () -> Void

    init(_ label: String, selected: Bool, action: @escaping () -> Void) {
        self.label = label
        self.selected = selected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .dsTypography(DsType.label)
                .foregroundStyle(selected ? DsColor.bg : DsColor.text)
                .lineLimit(1)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 10)
                .frame(minHeight: 40)
                .background(selected ? DsColor.text : DsColor.surfaceRaised)
                .clipShape(Capsule())
                .overlay {
                    if !selected {
                        Capsule()
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// v3/Switch 52×32.
struct DsSwitch: View {
    @Binding private var isOn: Bool
    private let enabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isOn: Binding<Bool>, enabled: Bool = true) {
        self._isOn = isOn
        self.enabled = enabled
    }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill((isOn ? DsColor.point : DsColor.lineStrong).opacity(enabled ? 1 : 0.4))
                    .frame(width: 52, height: 32)
                Circle()
                    .fill(isOn ? DsColor.onPoint : Color.white)
                    .frame(width: 24, height: 24)
                    .offset(x: isOn ? 24 : 4)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: isOn)
            .frame(minWidth: 52, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityRepresentation {
            Toggle("", isOn: $isOn)
                .labelsHidden()
        }
    }
}

struct DsRadio: View {
    private let selected: Bool

    init(selected: Bool) {
        self.selected = selected
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(selected ? DsColor.point : Color.clear)
                .frame(width: 22, height: 22)
                .overlay {
                    Circle()
                        .strokeBorder(selected ? DsColor.point : DsColor.lineStrong, lineWidth: 2)
                }

            if selected {
                Circle()
                    .fill(DsColor.surfaceRaised)
                    .frame(width: 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }
}

/// v3/Checkbox (24×24). 터치 영역 최소 48.
struct DsCheckbox: View {
    private let checked: Bool
    private let label: String?
    private let required: Bool
    private let onToggle: (Bool) -> Void

    init(
        checked: Bool,
        label: String? = nil,
        required: Bool = false,
        onToggle: @escaping (Bool) -> Void
    ) {
        self.checked = checked
        self.label = label
        self.required = required
        self.onToggle = onToggle
    }

    var body: some View {
        Button {
            onToggle(!checked)
        } label: {
            HStack(spacing: DsSpace.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(checked ? DsColor.point : DsColor.surfaceRaised)
                        .frame(width: 24, height: 24)
                        .overlay {
                            if !checked {
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(DsColor.lineStrong, lineWidth: 2)
                            }
                        }

                    if checked {
                        DsIcon(.check, size: 16, color: DsColor.onPoint)
                    }
                }

                if let label {
                    labelText(label)
                        .dsTypography(DsType.bodyStrong)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityValue(
            required
                ? (checked ? "필수 항목, 체크함" : "필수 항목, 체크 필요")
                : (checked ? "체크함" : "체크 안 함")
        )
    }

    private func labelText(_ text: String) -> Text {
        let base = Text(text).foregroundColor(DsColor.text)
        if required {
            return base + Text(" *").foregroundColor(DsColor.danger)
        }
        return base
    }
}

/// v3/Select 옵션 한 칸.
struct DsSelectOption: View {
    private let title: String
    private let description: String?
    private let selected: Bool
    private let action: () -> Void

    init(
        title: String,
        description: String? = nil,
        selected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.description = description
        self.selected = selected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: DsSpace.md) {
                DsRadio(selected: selected)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .dsTypography(DsType.bodyBold)
                        .foregroundStyle(DsColor.text)
                        .multilineTextAlignment(.leading)

                    if let description {
                        Text(description)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(selected ? DsColor.pointTint : DsColor.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: DsRadius.sm)
                    .strokeBorder(selected ? DsColor.point : DsColor.line, lineWidth: selected ? 2 : 1)
            }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
