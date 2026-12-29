import Foundation

struct PendingInquiryStore {
    let baseDirectory: URL
    let defaults: UserDefaults

    init(
        baseDirectory: URL = .applicationSupportDirectory,
        defaults: UserDefaults = .standard
    ) {
        self.baseDirectory = baseDirectory
        self.defaults = defaults
    }

    func directoryURL(for ownerId: Int64) -> URL {
        AccountStateCleaner.StorageScope.inquiryDirectory(for: ownerId, in: baseDirectory)
    }

    func fileURL(for ownerId: Int64) -> URL {
        directoryURL(for: ownerId).appending(path: "pending.json")
    }

    func load(for ownerId: Int64?) -> PendingInquiryUpload? {
        guard let ownerId else { return nil }
        let file = fileURL(for: ownerId)
        let legacyKey = AccountStateCleaner.StorageScope.legacyInquiryKey(for: ownerId)

        if FileManager.default.fileExists(atPath: file.path) {
            defaults.removeObject(forKey: legacyKey)
            if let data = try? Data(contentsOf: file),
               let decoded = try? JSONDecoder().decode(PendingInquiryUpload.self, from: data),
               decoded.receipt.ownerId == ownerId {
                return decoded
            }
            try? FileManager.default.removeItem(at: directoryURL(for: ownerId))
            return nil
        }

        guard let legacyData = defaults.data(forKey: legacyKey) else {
            defaults.removeObject(forKey: legacyKey)
            return nil
        }
        defaults.removeObject(forKey: legacyKey)
        guard let decoded = try? JSONDecoder().decode(PendingInquiryUpload.self, from: legacyData),
              decoded.receipt.ownerId == ownerId else {
            return nil
        }
        save(decoded, for: ownerId)
        return decoded
    }

    func save(_ value: PendingInquiryUpload, for ownerId: Int64) {
        let directory = directoryURL(for: ownerId)
        let file = fileURL(for: ownerId)
        defaults.removeObject(forKey: AccountStateCleaner.StorageScope.legacyInquiryKey(for: ownerId))
        guard let data = try? JSONEncoder().encode(value) else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
        } catch {
            // Keep in-memory state if disk write fails; never fall back to UserDefaults for photos.
        }
    }

    func clear(for ownerId: Int64) {
        defaults.removeObject(forKey: AccountStateCleaner.StorageScope.legacyInquiryKey(for: ownerId))
        let directory = directoryURL(for: ownerId)
        if FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
