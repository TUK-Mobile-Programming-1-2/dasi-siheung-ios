import Foundation

/// These keys belong to the authenticated host. Signup preferences are device scoped.
struct AccountStateCleaner {
    enum CacheKey: String, CaseIterable { case favorites, recentSearches, chatReferences, blockedMembers, searchConditions }

    var defaults = UserDefaults.standard
    var urlCache = URLCache.shared
    var now: () -> Date = { Date() }

    func transition(from previous: SessionIdentity?, to next: SessionIdentity?, reason: SessionEnd?) {
        if previous != nil && previous != next {
            for key in CacheKey.allCases { defaults.removeObject(forKey: key.rawValue) }
            urlCache.removeAllCachedResponses()
        }
        let currentNow = now()
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix("draft_") {
            let parts = key.split(separator: "_")
            guard parts.count == 3, let owner = Int64(parts[1]) else { continue }
            if let next {
                let draft = (value as? Data).flatMap { try? JSONDecoder().decode(StoredDraft.self, from: $0) }
                if owner != next.memberID || draft?.isExpired(now: currentNow) != false { defaults.removeObject(forKey: key) }
            } else if previous?.memberID == owner && reason != .expired {
                defaults.removeObject(forKey: key)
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
