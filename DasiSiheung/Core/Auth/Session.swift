import Foundation

enum SignupRole: String, Codable, Sendable { case user = "USER", provider = "PROVIDER" }

extension AccountRole {
    var signupRole: SignupRole { self == .creator ? .user : .provider }

    init(serverRole: String) throws {
        switch serverRole {
        case "USER": self = .creator
        case "PROVIDER": self = .provider
        default: throw APIError.unsupported
        }
    }
}

struct SessionIdentity: Hashable, Codable, Sendable {
    let memberID: Int64
    let role: AccountRole
}

struct SessionCredentials: Codable, Sendable {
    let identity: SessionIdentity
    let tokenType: String
    let accessToken: String
    let refreshToken: String
    var authorization: String { "\(tokenType) \(accessToken)" }

    init(_ dto: TokenDTO) throws {
        guard dto.member.id > 0, !dto.accessToken.isEmpty, !dto.refreshToken.isEmpty,
              dto.tokenType.caseInsensitiveCompare("Bearer") == .orderedSame,
              dto.accessToken.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw APIError(kind: .invalidResponse)
        }
        identity = SessionIdentity(memberID: dto.member.id, role: try AccountRole(serverRole: dto.member.role))
        tokenType = dto.tokenType
        accessToken = dto.accessToken
        refreshToken = dto.refreshToken
    }
}

enum SessionEnd: Sendable { case logout, expired, withdrawn }

struct SessionSnapshot: Equatable, Sendable {
    let generation: UInt64
    let identity: SessionIdentity?
    let end: SessionEnd?
}
