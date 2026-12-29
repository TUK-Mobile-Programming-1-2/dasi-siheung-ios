import Foundation
import Security

struct KeychainStore: Sendable {
    var service = "com.dasisiheung.ios.session"

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "session",
         kSecAttrSynchronizable: false]
    }

    func read() throws -> SessionCredentials? {
        var query = query
        query[kSecReturnData] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = value as? Data else {
            try clear()
            return nil
        }
        do {
            return try JSONDecoder().decode(SessionCredentials.self, from: data)
        } catch is DecodingError {
            try clear()
            return nil
        }
    }

    func save(_ session: SessionCredentials) throws {
        let attributes: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(session),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            try check(SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
