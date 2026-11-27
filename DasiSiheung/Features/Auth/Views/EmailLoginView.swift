import SwiftUI

struct EmailLoginView: View {
    @Bindable var model: EmailLoginModel
    var sessionExpired: Bool = false
    var accountWithdrawn: Bool = false
    let onSignup: () -> Void
    var onOpenPrivacy: (() -> Void)? = nil
    var onOpenTerms: (() -> Void)? = nil

    private var bannerMessage: String? {
        if let message = model.message {
            return message
        }
        if accountWithdrawn {
            return AuthMessages.accountWithdrawn
        }
        if sessionExpired {
            return AuthMessages.sessionExpired
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DsSpace.gutter) {
                        DsAppIcon()

                        VStack(alignment: .leading, spacing: DsSpace.sm) {
                            Text("이메일로 로그인")
                                .dsTypography(DsType.display)
                                .foregroundStyle(DsColor.text)
                            Text("이메일과 비밀번호를 입력해 주세요")
                                .dsTypography(DsType.body)
                                .foregroundStyle(DsColor.textSub)
                        }

                        #if DEBUG
                        DemoAccountSelector(
                            currentEmail: model.email,
                            isSubmitting: model.isSubmitting,
                            onEmail: model.onEmail,
                            onPassword: model.onPassword
                        )
                        #endif

                        DsTextField(
                            "이메일",
                            text: Binding(
                                get: { model.email },
                                set: { model.onEmail($0) }
                            ),
                            error: model.emailError,
                            enabled: !model.isSubmitting,
                            keyboardType: .emailAddress,
                            textContentType: .emailAddress,
                            autocapitalization: .never,
                            submitLabel: .next,
                            onFocusChange: { focused in
                                if focused {
                                    withAnimation {
                                        scrollProxy.scrollTo("emailField", anchor: .center)
                                    }
                                }
                            }
                        )
                        .id("emailField")

                        DsTextField(
                            "비밀번호",
                            text: Binding(
                                get: { model.password },
                                set: { model.onPassword($0) }
                            ),
                            error: model.passwordError,
                            enabled: !model.isSubmitting,
                            isSecure: true,
                            textContentType: .password,
                            submitLabel: .go,
                            onFocusChange: { focused in
                                if focused {
                                    withAnimation {
                                        scrollProxy.scrollTo("passwordField", anchor: .center)
                                    }
                                }
                            },
                            onSubmit: {
                                Task { await model.submit() }
                            }
                        )
                        .id("passwordField")

                        #if DEBUG
                        DemoAccountSummary(email: model.email)
                        #endif

                        if let bannerMessage {
                            DsFakeDataBanner(bannerMessage)
                        }

                        #if DEBUG
                        if model.isDemo {
                            DsFakeDataBanner(AuthMessages.demoAuthNotice)
                        }
                        #endif

                        HStack(spacing: 4) {
                            Text("아직 회원이 아니신가요?")
                                .dsTypography(DsType.label)
                                .foregroundStyle(DsColor.textSub)
                            Button(action: onSignup) {
                                Text("회원가입")
                                    .dsTypography(DsType.labelBold)
                                    .foregroundStyle(DsColor.pointText)
                                    .padding(.horizontal, 8)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isSubmitting)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.top, 64)
                    .padding(.bottom, DsSpace.gutter)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            VStack(spacing: DsSpace.sm) {
                DsPrimaryButton("로그인", loading: model.isSubmitting) {
                    Task { await model.submit() }
                }
                LegalFooterLinks(
                    onOpenPrivacy: onOpenPrivacy,
                    onOpenTerms: onOpenTerms
                )
                .frame(maxWidth: .infinity)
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
    }
}

struct LegalFooterLinks: View {
    var onOpenPrivacy: (() -> Void)? = nil
    var onOpenTerms: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if onOpenPrivacy == nil && onOpenTerms == nil {
            Text("개인정보 처리방침 · 서비스 이용약관")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .multilineTextAlignment(.center)
        } else {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 4))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                if let onOpenPrivacy {
                    Button(action: onOpenPrivacy) {
                        Text("개인정보 처리방침")
                            .underline()
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .padding(.horizontal, 6)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("개인정보 처리방침")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .padding(.horizontal, 6)
                }

                if !dynamicTypeSize.isAccessibilitySize {
                    Text("·")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }

                if let onOpenTerms {
                    Button(action: onOpenTerms) {
                        Text("서비스 이용약관")
                            .underline()
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .padding(.horizontal, 6)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("서비스 이용약관")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .padding(.horizontal, 6)
                }
            }
        }
    }
}
