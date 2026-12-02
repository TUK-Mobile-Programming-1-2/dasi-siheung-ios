import Foundation

extension Endpoints {
    static func signup(body: SignupRequest) -> Endpoint<MemberSummaryDTO> {
        return Endpoint(.post, "auth/signup", body: .json(body), access: .anonymous)
    }

    static func sendPhoneOtp(body: PhoneOtpRequest) -> Endpoint<EmptyResponse> {
        return Endpoint(.post, "auth/phone/otp", body: .json(body), access: .anonymous)
    }

    static func verifyPhoneOtp(body: PhoneOtpVerifyRequest) -> Endpoint<PhoneVerificationDTO> {
        return Endpoint(.post, "auth/phone/otp/verify", body: .json(body), access: .anonymous)
    }

    static func login(body: LoginRequest) -> Endpoint<TokenDTO> {
        return Endpoint(.post, "auth/login", body: .json(body), access: .anonymous)
    }

    static func logout(body: RefreshTokenRequest) -> Endpoint<EmptyResponse> {
        return Endpoint(.post, "auth/logout", body: .json(body), access: .anonymous)
    }

    static func refresh(body: RefreshTokenRequest) -> Endpoint<TokenDTO> {
        return Endpoint(.post, "auth/refresh", body: .json(body), access: .anonymous)
    }
}
