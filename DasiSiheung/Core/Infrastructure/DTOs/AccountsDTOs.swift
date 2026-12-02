import Foundation

struct MyProfileDTO: Codable, Sendable {
    var id: Int64
    var email: String = ""
    var name: String = ""
    var phone: String?
    var role: String = ""
    var status: String = ""
    var createdAt: String?
    var profileImageUrl: String?
}

extension MyProfileDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        email = try values.decodeIfPresent(String.self, forKey: .email) ?? ""
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        phone = try values.decodeIfPresent(String.self, forKey: .phone)
        role = try values.decodeIfPresent(String.self, forKey: .role) ?? ""
        status = try values.decodeIfPresent(String.self, forKey: .status) ?? ""
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        profileImageUrl = try values.decodeIfPresent(String.self, forKey: .profileImageUrl)
    }
}

struct NotificationSettingsBody: Codable, Sendable {
    var push: Bool
    var chat: Bool
    var activity: Bool
    var favoriteSpace: Bool
    var marketing: Bool
    var dndEnabled: Bool
    var dndStartHour: Int
    var dndEndHour: Int
}

struct BlockedMemberDTO: Codable, Sendable {
    var id: Int64
    var name: String = ""
    var profileImageUrl: String?
    var blockedAt: String?
}

extension BlockedMemberDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        profileImageUrl = try values.decodeIfPresent(String.self, forKey: .profileImageUrl)
        blockedAt = try values.decodeIfPresent(String.self, forKey: .blockedAt)
    }
}

struct ChangePasswordRequest: Codable, Sendable {
    var currentPassword: String
    var newPassword: String
}

struct LoginRequest: Codable, Sendable {
    var email: String
    var password: String
}

struct MemberSummaryDTO: Codable, Sendable {
    var id: Int64
    var email: String = ""
    var name: String = ""
    var role: String
}

extension MemberSummaryDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        email = try values.decodeIfPresent(String.self, forKey: .email) ?? ""
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = try values.decode(String.self, forKey: .role)
    }
}

struct RefreshTokenRequest: Codable, Sendable {
    var refreshToken: String
}

struct SignupRequest: Codable, Sendable {
    var email: String
    var password: String
    var name: String
    var phone: String
    var phoneVerificationToken: String
    var role: SignupRole
}

struct PhoneOtpRequest: Codable, Sendable {
    var phone: String
}

struct PhoneOtpVerifyRequest: Codable, Sendable {
    var phone: String
    var code: String
}

/// Signup phone check result: the token is valid for the verified number only and is never persisted.
struct PhoneVerificationDTO: Codable, Sendable {
    var phoneVerificationToken: String
    var expiresIn: Int64 = 0
}

extension PhoneVerificationDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        phoneVerificationToken = try values.decode(String.self, forKey: .phoneVerificationToken)
        expiresIn = try values.decodeIfPresent(Int64.self, forKey: .expiresIn) ?? 0
    }
}

struct TokenDTO: Codable, Sendable {
    var tokenType: String = "Bearer"
    var accessToken: String
    var accessTokenExpiresIn: Int64 = 0
    var refreshToken: String
    var refreshTokenExpiresIn: Int64 = 0
    var member: MemberSummaryDTO
}

extension TokenDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        tokenType = try values.decodeIfPresent(String.self, forKey: .tokenType) ?? "Bearer"
        accessToken = try values.decode(String.self, forKey: .accessToken)
        accessTokenExpiresIn = try values.decodeIfPresent(Int64.self, forKey: .accessTokenExpiresIn) ?? 0
        refreshToken = try values.decode(String.self, forKey: .refreshToken)
        refreshTokenExpiresIn = try values.decodeIfPresent(Int64.self, forKey: .refreshTokenExpiresIn) ?? 0
        member = try values.decode(MemberSummaryDTO.self, forKey: .member)
    }
}

struct UpdateProfileRequest: Codable, Sendable {
    var name: String?
    var phone: String?
}

struct WithdrawRequest: Codable, Sendable {
    var password: String
}
