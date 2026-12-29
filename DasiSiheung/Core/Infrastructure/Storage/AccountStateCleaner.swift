import Foundation

/// Cleans authenticated per-account caches, drafts, and local attachments on account transitions.
/// Signup preferences remain device scoped.
struct AccountStateCleaner {
    enum StorageScope {
        static let providerDirectoryName = "Provider"
        static let inquiryDirectoryName = "Inquiry"
        static let legacyInquiryKeyPrefix = "pending_inquiry_upload_v1_"

        static func providerDirectory(
            for memberID: Int64,
            in baseDirectory: URL = .applicationSupportDirectory
        ) -> URL {
            baseDirectory
                .appending(path: providerDirectoryName, directoryHint: .isDirectory)
                .appending(path: String(memberID), directoryHint: .isDirectory)
        }

        static func inquiryDirectory(
            for ownerID: Int64,
            in baseDirectory: URL = .applicationSupportDirectory
        ) -> URL {
            baseDirectory
                .appending(path: inquiryDirectoryName, directoryHint: .isDirectory)
                .appending(path: String(ownerID), directoryHint: .isDirectory)
        }

        static func legacyInquiryKey(for ownerID: Int64) -> String {
            legacyInquiryKeyPrefix + String(ownerID)
        }
    }

    var defaults = UserDefaults.standard
    var urlCache = URLCache.shared
    var applicationSupportDirectory: URL = .applicationSupportDirectory
    var now: () -> Date = { Date() }

    func transition(from previous: SessionIdentity?, to next: SessionIdentity?, reason: SessionEnd?) {
        if previous != nil && previous != next {
            urlCache.removeAllCachedResponses()
        }
        let currentNow = now()
        for (key, value) in defaults.dictionaryRepresentation() {
            if key.hasPrefix("draft_") {
                let parts = key.split(separator: "_")
                guard parts.count == 3, let owner = Int64(parts[1]) else { continue }
                if let next {
                    let draft = (value as? Data).flatMap { try? JSONDecoder().decode(StoredDraft.self, from: $0) }
                    if owner != next.memberID || draft?.isExpired(now: currentNow) != false {
                        defaults.removeObject(forKey: key)
                    }
                } else if shouldRemoveData(for: owner, previous: previous, next: next, reason: reason) {
                    defaults.removeObject(forKey: key)
                }
            } else if key.hasPrefix(StorageScope.legacyInquiryKeyPrefix) {
                let suffix = key.dropFirst(StorageScope.legacyInquiryKeyPrefix.count)
                guard let owner = Int64(suffix) else { continue }
                if shouldRemoveData(for: owner, previous: previous, next: next, reason: reason) {
                    defaults.removeObject(forKey: key)
                }
            }
        }
        cleanMemberDirectories(
            named: StorageScope.inquiryDirectoryName,
            previous: previous,
            next: next,
            reason: reason
        )
        cleanMemberDirectories(
            named: StorageScope.providerDirectoryName,
            previous: previous,
            next: next,
            reason: reason
        )
    }

    private func shouldRemoveData(
        for owner: Int64,
        previous: SessionIdentity?,
        next: SessionIdentity?,
        reason: SessionEnd?
    ) -> Bool {
        if let next {
            return owner != next.memberID
        }
        return previous?.memberID == owner && reason != .expired
    }

    private func cleanMemberDirectories(
        named folderName: String,
        previous: SessionIdentity?,
        next: SessionIdentity?,
        reason: SessionEnd?
    ) {
        let root = applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        ) else {
            return
        }
        for entry in entries {
            guard let owner = Int64(entry.lastPathComponent) else { continue }
            if shouldRemoveData(for: owner, previous: previous, next: next, reason: reason) {
                try? FileManager.default.removeItem(at: entry)
            }
        }
    }

    struct StoredDraft: Codable {
        let savedAt: Date
        let payload: Data
        var isExpired: Bool { isExpired(now: Date()) }
        func isExpired(now: Date) -> Bool { now.timeIntervalSince(savedAt) >= 30 * 86400 }
    }
}
