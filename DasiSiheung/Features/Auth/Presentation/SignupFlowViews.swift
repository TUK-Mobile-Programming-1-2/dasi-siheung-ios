import SwiftUI

struct SignupContainerView: View {
    @Bindable var model: SignupModel
    let role: AccountRole
    let onChangeRole: () -> Void
    let onExit: () -> Void
    let onFinished: () -> Void
    var onViewTerm: ((SignupTerm) -> Void)? = nil
    var onOpenPrivacy: (() -> Void)? = nil
    var onOpenTerms: (() -> Void)? = nil

    @State private var isConfirmingExit = false

    var body: some View {
        Group {
            switch model.step {
            case .terms:
                TermsStepView(
                    model: model,
                    role: role,
                    onBack: handleBack,
                    onViewTerm: handleViewTerm,
                    onChangeRole: onChangeRole
                )
            case .account:
                AccountStepView(
                    model: model,
                    role: role,
                    onBack: handleBack
                )
            case .done:
                DoneStepView(
                    model: model,
                    role: role,
                    onFinished: onFinished,
                    onOpenPrivacy: onOpenPrivacy,
                    onOpenTerms: onOpenTerms
                )
            }
        }
        .alert("회원가입을 종료할까요?", isPresented: $isConfirmingExit) {
            Button("가입 종료", role: .destructive) {
                onExit()
            }
            Button("계속 가입하기", role: .cancel) {}
        } message: {
            Text("종료하면 작성 중인 가입 정보가 사라져요.")
        }
        .alert(
            model.viewingTerm?.displayTitle ?? "",
            isPresented: Binding(
                get: { model.viewingTerm != nil },
                set: { if !$0 { model.view(nil) } }
            )
        ) {
            Button("닫기") {
                model.view(nil)
            }
        } message: {
            Text("약관 본문은 운영 문서가 확정되면 이곳에 보여 드려요.")
        }
    }

    private func handleBack() {
        switch model.requestBack(active: true) {
        case .confirmExit:
            isConfirmingExit = true
        case .finish:
            onFinished()
        case .ignore, .previousStep:
            break
        }
    }

    private func handleViewTerm(_ term: SignupTerm) {
        if term.legalDocument != nil, let onViewTerm {
            onViewTerm(term)
        } else {
            model.view(term)
        }
    }
}

private struct SignupScaffold<Bottom: View, BodyContent: View>: View {
    let step: SignupStep
    let onBack: () -> Void
    @ViewBuilder let bottom: () -> Bottom
    @ViewBuilder let bodyContent: () -> BodyContent

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: DsSpace.sm) {
                HStack {
                    Text(step.label)
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.textSub)
                    Spacer()
                    Text("\(step.stepNumber)/3")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.pointText)
                }

                GeometryReader { proxy in
                    let fraction = CGFloat(step.stepNumber) / 3.0
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(DsColor.surface)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(DsColor.point)
                            .frame(width: proxy.size.width * fraction)
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    bodyContent()
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 24)
                .padding(.bottom, DsSpace.gutter)
            }
            .dsScrollEdgeEffect(.all)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: DsSpace.sm) {
                bottom()
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(DsColor.bg.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        .navigationTitle("회원가입")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: onBack) {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel("뒤로")
            }
        }
    }
}

private struct TermsStepView: View {
    @Bindable var model: SignupModel
    let role: AccountRole
    let onBack: () -> Void
    let onViewTerm: (SignupTerm) -> Void
    let onChangeRole: () -> Void

    var body: some View {
        let isProvider = role == .provider
        SignupScaffold(step: .terms, onBack: onBack) {
            DsPrimaryButton("다음", enabled: model.termsOk) {
                model.next()
            }
        } bodyContent: {
            Text("약관에 동의해 주세요")
                .dsTypography(DsType.title)
                .foregroundStyle(DsColor.text)

            Spacer().frame(height: 12)

            VStack(spacing: 0) {
                Button {
                    model.toggleAll()
                } label: {
                    HStack(spacing: 12) {
                        SignupCheckbox(checked: model.allAgreed)
                        Text("전체 약관에 모두 동의합니다")
                            .dsTypography(DsType.bodyStrong)
                            .foregroundStyle(DsColor.text)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .fill(DsColor.surface)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.allAgreed ? [.isButton, .isSelected] : [.isButton])

                Spacer().frame(height: 4)

                ForEach(SignupTerm.allCases) { term in
                    let isAgreed = model.agreed.contains(term)
                    HStack(spacing: 0) {
                        Button {
                            model.toggle(term)
                        } label: {
                            HStack(spacing: 12) {
                                SignupCheckbox(checked: isAgreed)
                                Text(term.label)
                                    .dsTypography(DsType.body)
                                    .foregroundStyle(DsColor.text)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.leading, DsSpace.gutter)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isAgreed ? [.isButton, .isSelected] : [.isButton])

                        if term.isViewable {
                            Button {
                                onViewTerm(term)
                            } label: {
                                Text("보기")
                                    .dsTypography(DsType.caption)
                                    .foregroundStyle(DsColor.textSub)
                                    .frame(width: 48, height: 48)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(term.label) 보기")
                        }
                    }
                    .frame(minHeight: 48)
                }
            }

            Spacer().frame(height: 20)

            Text("가입 유형")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)

            Spacer().frame(height: 4)

            Text("처음 화면에서 고른 유형으로 가입해요. 나중에 설정 > 계정 전환에서 바꿀 수 있어요.")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            Spacer().frame(height: 8)

            HStack(spacing: DsSpace.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isProvider ? "공간 제공자로 가입해요" : "창작자로 가입해요")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)
                    Text(isProvider ? "내 공간을 창작자에게 단기 대관해요" : "빈 공간에서 전시·팝업·모임을 열어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onChangeRole) {
                    Text("유형 바꾸기")
                        .dsTypography(DsType.label)
                        .foregroundStyle(DsColor.pointText)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, DsSpace.gutter)
            .padding(.trailing, DsSpace.sm)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: DsRadius.sm)
                    .fill(DsColor.surface)
            )
        }
    }
}

private struct AccountStepView: View {
    @Bindable var model: SignupModel
    let role: AccountRole
    let onBack: () -> Void

    @State private var emailLeft = false

    private var phoneBinding: Binding<String> {
        Binding(
            get: { AuthValidation.formatPhone(model.phoneDigits) },
            set: { newValue in
                model.onPhone(
                    Self.updatedPhoneInput(
                        previousDigits: model.phoneDigits,
                        newFormattedValue: newValue
                    )
                )
            }
        )
    }

    private var submitButtonTitle: String {
        #if DEBUG
        return model.isDemo ? "가입 정보 확인" : "가입하기"
        #else
        return "가입하기"
        #endif
    }

    var body: some View {
        SignupScaffold(step: .account, onBack: onBack) {
            #if DEBUG
            if model.isDemo {
                DsFakeDataBanner(AuthMessages.demoAuthNotice)
            }
            #endif
            DsPrimaryButton(
                submitButtonTitle,
                enabled: model.canSubmit,
                loading: model.isSubmitting
            ) {
                Task { await model.submit(role: role) }
            }
        } bodyContent: {
            Text("계정 정보를\n입력해 주세요")
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)

            Spacer().frame(height: 16)

            VStack(alignment: .leading, spacing: DsSpace.md) {
                DsTextField(
                    "이메일",
                    text: Binding(
                        get: { model.email },
                        set: { model.onEmail($0) }
                    ),
                    error: (emailLeft && !AuthValidation.isEmail(model.email))
                        ? "올바른 이메일을 254자 이내로 입력해 주세요"
                        : nil,
                    enabled: !model.isSubmitting,
                    keyboardType: .emailAddress,
                    textContentType: .emailAddress,
                    autocapitalization: .never,
                    submitLabel: .next,
                    onFocusChange: { hasFocus in
                        if !hasFocus && !model.email.isEmpty {
                            emailLeft = true
                        }
                    }
                )

                VStack(alignment: .leading, spacing: 6) {
                    DsTextField(
                        "비밀번호",
                        text: Binding(
                            get: { model.password },
                            set: { model.onPassword($0) }
                        ),
                        errorBorder: !model.password.isEmpty && !model.passwordCheck.ok,
                        enabled: !model.isSubmitting,
                        isSecure: true,
                        textContentType: .newPassword,
                        submitLabel: .next
                    )

                    PasswordRuleHint(
                        text: "영문과 숫자를 포함해 8~64자",
                        ok: model.password.isEmpty ? nil : model.passwordCheck.ok
                    )
                }

                DsTextField(
                    "비밀번호 확인",
                    text: Binding(
                        get: { model.confirmPassword },
                        set: { model.onConfirmPassword($0) }
                    ),
                    error: (!model.confirmPassword.isEmpty && !model.confirmMatches)
                        ? "비밀번호가 일치하지 않아요"
                        : nil,
                    enabled: !model.isSubmitting,
                    isSecure: true,
                    textContentType: .newPassword,
                    submitLabel: .next
                )

                DsTextField(
                    "이름",
                    text: Binding(
                        get: { model.name },
                        set: { model.onName($0) }
                    ),
                    error: (!model.name.isEmpty && !AuthValidation.isName(model.name))
                        ? "이름을 30자 이내로 입력해 주세요"
                        : nil,
                    enabled: !model.isSubmitting,
                    textContentType: .name,
                    submitLabel: .next
                )

                DsTextField(
                    "휴대폰 번호",
                    text: phoneBinding,
                    error: (!model.phoneDigits.isEmpty && AuthValidation.normalizePhone(model.phoneDigits) == nil)
                        ? "휴대폰 번호 형식을 확인해 주세요"
                        : nil,
                    enabled: !model.isSubmitting && !model.isPhoneBusy,
                    keyboardType: .phonePad,
                    textContentType: .telephoneNumber,
                    submitLabel: .done
                )

                PhoneVerificationSection(model: model)
            }

            if let message = model.message {
                Spacer().frame(height: 12)
                DsFakeDataBanner(message)
            }
        }
    }

    private static func updatedPhoneInput(previousDigits: String, newFormattedValue: String) -> String {
        let oldFormatted = AuthValidation.formatPhone(previousDigits)
        let newDigits = AuthValidation.digitsOnlyPhone(newFormattedValue)
        guard newFormattedValue.count == oldFormatted.count - 1,
              newDigits == previousDigits else {
            return newFormattedValue
        }
        // When backspace deletes an auto-inserted hyphen, also drop the digit before it.
        let oldChars = Array(oldFormatted)
        let newChars = Array(newFormattedValue)
        var diffIndex = newChars.count
        for index in newChars.indices where oldChars[index] != newChars[index] {
            diffIndex = index
            break
        }
        let digitsBeforeDiff = oldChars.prefix(diffIndex).filter { $0 >= "0" && $0 <= "9" }.count
        guard digitsBeforeDiff > 0 else { return newFormattedValue }
        var mutableDigits = Array(previousDigits)
        let removeIndex = min(digitsBeforeDiff - 1, mutableDigits.count - 1)
        mutableDigits.remove(at: removeIndex)
        return String(mutableDigits)
    }
}

/// Signup SMS check under the phone field. DsButton keeps a 52pt minimum height.
private struct PhoneVerificationSection: View {
    let model: SignupModel

    var body: some View {
        if model.phoneVerified {
            PasswordRuleHint(text: "휴대폰 인증이 완료됐어요", ok: true)
        } else {
            DsButton(
                model.codeSent ? "인증번호 다시 받기" : "인증번호 받기",
                style: .secondary,
                enabled: AuthValidation.normalizePhone(model.phoneDigits) != nil
                    && !model.isPhoneBusy
                    && !model.isSubmitting
            ) {
                Task { await model.sendCode() }
            }

            if model.codeSent {
                DsTextField(
                    "인증번호 6자리",
                    text: Binding(
                        get: { model.code },
                        set: { model.onCode($0) }
                    ),
                    enabled: !model.isPhoneBusy && !model.isSubmitting,
                    keyboardType: .numberPad,
                    textContentType: .oneTimeCode,
                    submitLabel: .done
                )

                DsButton(
                    "인증 확인",
                    style: .secondary,
                    enabled: AuthValidation.isOtp(model.code) && !model.isPhoneBusy && !model.isSubmitting
                ) {
                    Task { await model.verifyCode() }
                }
            }
        }
    }
}

private struct DoneStepView: View {
    let model: SignupModel
    let role: AccountRole
    let onFinished: () -> Void
    var onOpenPrivacy: (() -> Void)? = nil
    var onOpenTerms: (() -> Void)? = nil

    private var guideSteps: [(title: String, subtitle: String)] {
        if role == .provider {
            return [
                ("첫 공간 등록하기", "빈 상가 정보와 권한 증빙을 올려요"),
                ("검수 결과 받기", "영업일 1~2일 안에 알림으로 알려 드려요"),
                ("신청 받고 승인하기", "창작자 신청을 검토하고 대화로 조건을 맞춰요")
            ]
        } else {
            return [
                ("공간 둘러보기", "정왕·거북섬·배곧의 빈 상가를 지도에서 찾아요"),
                ("관심 공간 찜하기", "마음에 드는 공간을 저장하고 비교해요"),
                ("커뮤니티 둘러보기", "비품 대여·공동 기획 글을 확인해요")
            ]
        }
    }

    private var doneTitle: String {
        #if DEBUG
        return model.isDemo ? "가입 정보 확인" : "가입이 완료되었어요"
        #else
        return "가입이 완료되었어요"
        #endif
    }

    private var doneSubtitle: String {
        #if DEBUG
        return model.isDemo ? "실제 가입은 서버 연결 후 가능해요." : "가입한 이메일로 로그인해 주세요."
        #else
        return "가입한 이메일로 로그인해 주세요."
        #endif
    }

    var body: some View {
        let isProvider = role == .provider
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Circle()
                        .fill(DsColor.pointTint)
                        .frame(width: 80, height: 80)
                        .overlay {
                            DsIcon(.party, size: 36, color: DsColor.point)
                        }

                    VStack(alignment: .leading, spacing: DsSpace.sm) {
                        Text(doneTitle)
                            .dsTypography(DsType.display)
                            .foregroundStyle(DsColor.text)
                            .accessibilityAddTraits(.isHeader)
                        Text(doneSubtitle)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                    }

                    #if DEBUG
                    if model.isDemo {
                        DsFakeDataBanner("개발용 화면이에요 · 서버 연결 전이라 실제 계정은 만들어지지 않았어요")
                    }
                    #endif

                    VStack(spacing: DsSpace.md) {
                        SignupSummaryRow(label: "이메일", value: model.email)
                        SignupSummaryRow(label: "이름", value: model.name)
                        SignupSummaryRow(label: "휴대폰 번호", value: AuthValidation.formatPhone(model.phoneDigits))
                        SignupSummaryRow(label: "회원 유형", value: isProvider ? "제공자" : "창작자")
                    }
                    .padding(DsSpace.gutter)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: DsRadius.card)
                            .fill(DsColor.surface)
                    )

                    Text("이렇게 시작해 보세요")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)

                    VStack(spacing: 0) {
                        ForEach(guideSteps, id: \.title) { item in
                            HStack(spacing: DsSpace.sm) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .dsTypography(DsType.bodyStrong)
                                        .foregroundStyle(DsColor.text)
                                    Text(item.subtitle)
                                        .dsTypography(DsType.caption)
                                        .foregroundStyle(DsColor.textSub)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                DsIcon(.chevronRight, size: 24, color: DsColor.textSub)
                                    .frame(width: 48, height: 48)
                            }
                            .padding(.trailing, DsSpace.sm)
                            .padding(.vertical, 10)
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 60)
                .padding(.bottom, DsSpace.gutter)
            }

            VStack(spacing: DsSpace.sm) {
                DsPrimaryButton("로그인 화면으로") {
                    onFinished()
                }
                LegalFooterLinks(
                    onOpenPrivacy: onOpenPrivacy,
                    onOpenTerms: onOpenTerms
                )
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(DsColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
    }
}

private struct SignupCheckbox: View {
    let checked: Bool

    var body: some View {
        if checked {
            Circle()
                .fill(DsColor.point)
                .frame(width: 24, height: 24)
                .overlay {
                    DsIcon(.check, size: 16, color: DsColor.onPoint)
                }
        } else {
            RoundedRectangle(cornerRadius: 7)
                .fill(DsColor.surfaceRaised)
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(DsColor.lineStrong, lineWidth: 1.5)
                )
                .frame(width: 24, height: 24)
        }
    }
}

private struct PasswordRuleHint: View {
    let text: String
    let ok: Bool?

    private var prefix: String {
        switch ok {
        case true: return "✓ "
        case false: return "✗ "
        case nil: return ""
        }
    }

    private var color: Color {
        switch ok {
        case true: return DsColor.text
        case false: return DsColor.danger
        case nil: return DsColor.textSub
        }
    }

    var body: some View {
        Text(prefix + text)
            .dsTypography(DsType.caption)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SignupSummaryRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Spacer()
            Text(value)
                .dsTypography(DsType.bodyStrong)
                .foregroundStyle(DsColor.text)
                .multilineTextAlignment(.trailing)
        }
    }
}
