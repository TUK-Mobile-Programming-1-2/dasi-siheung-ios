import Foundation

/// Validated public web URLs and support contact for App Store / release compliance.
/// Empty or invalid defaults remain `nil` until approved HTTPS URLs are supplied via Info.plist or environment.
enum LegalConfig {
    private static let emailRegex = try! NSRegularExpression(pattern: "^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")

    static var privacyPolicyURL: URL? {
        parseHTTPSURL(rawValue(for: "PRIVACY_POLICY_URL"))
    }

    static var termsOfServiceURL: URL? {
        parseHTTPSURL(rawValue(for: "TERMS_OF_SERVICE_URL"))
    }

    static var locationTermsURL: URL? {
        parseHTTPSURL(rawValue(for: "LOCATION_TERMS_URL"))
    }

    static var accountDeletionURL: URL? {
        parseHTTPSURL(rawValue(for: "ACCOUNT_DELETION_URL"))
    }

    static var supportEmail: String? {
        parseSupportEmail(rawValue(for: "SUPPORT_EMAIL"))
    }

    static func url(for route: String) -> URL? {
        switch route {
        case "terms": return termsOfServiceURL
        case "privacy": return privacyPolicyURL
        case "location": return locationTermsURL
        default: return nil
        }
    }

    static func parseHTTPSURL(_ raw: String?) -> URL? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsDisallowedCharacters(trimmed) else { return nil }
        guard let components = URLComponents(string: trimmed) else { return nil }
        guard let scheme = components.scheme,
              scheme.caseInsensitiveCompare("https") == .orderedSame else {
            return nil
        }
        guard let host = components.host, !host.isEmpty else { return nil }
        guard components.user == nil,
              components.password == nil,
              components.percentEncodedUser == nil,
              components.percentEncodedPassword == nil else {
            return nil
        }
        return URL(string: trimmed)
    }

    static func parseSupportEmail(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsDisallowedCharacters(trimmed) else { return nil }
        let range = NSRange(location: 0, length: trimmed.utf16.count)
        guard emailRegex.firstMatch(in: trimmed, options: [], range: range) != nil else {
            return nil
        }
        return trimmed
    }

    private static func rawValue(for key: String) -> String? {
        ProcessInfo.processInfo.environment[key]
            ?? (Bundle.main.object(forInfoDictionaryKey: key) as? String)
    }

    private static func containsDisallowedCharacters(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            scalar == "\"" ||
            scalar == "\\" ||
            CharacterSet.controlCharacters.contains(scalar) ||
            CharacterSet.whitespacesAndNewlines.contains(scalar)
        }
    }
}
