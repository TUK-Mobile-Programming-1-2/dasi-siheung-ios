import Foundation

enum AuthValidation {
    struct PasswordCheck: Equatable, Sendable {
        let lengthAndMix: Bool
        var ok: Bool { lengthAndMix }
    }

    // Use explicit ASCII ranges [0-9] so non-ASCII Unicode numerals are never accepted.
    private static let phoneRegex = try! NSRegularExpression(pattern: #"^01[016789]-?[0-9]{3,4}-?[0-9]{4}$"#)
    private static let emailRegex = try! NSRegularExpression(pattern: #"^[^\s@]+@[^\s@.]+(\.[^\s@.]+)*$"#)
    private static let passwordRegex = try! NSRegularExpression(pattern: #"^(?=.*[A-Za-z])(?=.*[0-9]).{8,64}$"#)

    private static func matchesEntireString(_ regex: NSRegularExpression, in value: String) -> Bool {
        guard !value.contains(where: \.isNewline) else { return false }
        let fullRange = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.firstMatch(in: value, range: fullRange)?.range == fullRange
    }

    /// Required, at most 254 characters, and a single `local@domain` shape without whitespace.
    static func isEmail(_ email: String) -> Bool {
        email.count <= 254 && matchesEntireString(emailRegex, in: email)
    }

    static func checkPassword(_ password: String) -> PasswordCheck {
        PasswordCheck(lengthAndMix: matchesEntireString(passwordRegex, in: password))
    }

    static func isName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 30
    }

    static func normalizePhone(_ input: String) -> String? {
        guard matchesEntireString(phoneRegex, in: input) else { return nil }
        return input.replacingOccurrences(of: "-", with: "")
    }

    /// Signup SMS code: exactly six ASCII digits.
    static func isOtp(_ code: String) -> Bool {
        code.count == 6 && code.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    static func digitsOnlyPhone(_ input: String) -> String {
        String(input.filter { $0 >= "0" && $0 <= "9" }.prefix(11))
    }

    static func formatPhone(_ digits: String) -> String {
        let split = digits.count == 10 ? 6 : 7
        if digits.count <= 3 {
            return digits
        }
        let prefix = String(digits.prefix(3))
        if digits.count <= split {
            return "\(prefix)-\(digits.dropFirst(3))"
        }
        let start = digits.index(digits.startIndex, offsetBy: 3)
        let middleEnd = digits.index(digits.startIndex, offsetBy: split)
        let middle = String(digits[start..<middleEnd])
        let tail = String(digits[middleEnd...])
        return "\(prefix)-\(middle)-\(tail)"
    }
}
