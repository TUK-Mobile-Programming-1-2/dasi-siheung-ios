import Foundation
import Observation

// MARK: - MyPageViewModel

@MainActor
@Observable
final class MyPageViewModel {
    let role: AccountRole
    private let service: any AccountServiceProtocol

    private(set) var profile: CommonMyProfile
    private(set) var loadFailed: Bool = false
    private(set) var isLoading: Bool = false

    init(
        role: AccountRole,
        service: any AccountServiceProtocol = LiveAccountService()
    ) {
        self.role = role
        self.service = service
        self.profile = CommonMyProfile.blank(role: role)
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let loaded = try await service.fetchMe(roleFallback: role)
            profile = loaded
            loadFailed = false
        } catch is CancellationError {
            return
        } catch {
            if profile.name.isEmpty {
                loadFailed = true
            }
        }
    }

    func applyProfile(_ updated: CommonMyProfile) {
        profile = updated
        loadFailed = false
    }
}

// MARK: - SettingsViewModel

@MainActor
@Observable
final class SettingsViewModel {
    static let notificationSaveFailed = "알림 설정을 저장하지 못했어요. 잠시 뒤 다시 시도해 주세요"

    private let service: any AccountServiceProtocol
    private let themeStore: ThemeModeStore
    private let cacheDirectory: URL?
    private let urlCache: URLCache

    private(set) var profile: CommonMyProfile
    private(set) var settings: CommonNotificationSettings = CommonNotificationSettings()
    private(set) var settingsFresh: Bool = false
    private(set) var cacheBytes: Int64 = 0
    private(set) var busy: Bool = false
    var message: String?

    private var writeCount: UInt64 = 0
    private var readSequence: UInt64 = 0
    private var landedReadSequence: UInt64 = 0

    var themeMode: ThemeMode {
        themeStore.mode
    }

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = LiveAccountService(),
        themeStore: ThemeModeStore? = nil,
        cacheDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
        urlCache: URLCache = .shared
    ) {
        self.profile = profile
        self.service = service
        self.themeStore = themeStore ?? .shared
        self.cacheDirectory = cacheDirectory
        self.urlCache = urlCache
        refreshCache()
    }

    func syncProfile(_ updated: CommonMyProfile) {
        profile = updated
    }

    func setThemeMode(_ mode: ThemeMode) {
        themeStore.mode = mode
    }

    func consumeMessage() {
        message = nil
    }

    func refreshNotificationSettings() async {
        let writeAtStart = writeCount
        readSequence &+= 1
        let readId = readSequence

        do {
            let body = try await service.fetchNotificationSettings()
            if writeAtStart == writeCount && readId > landedReadSequence {
                landedReadSequence = readId
                settings = body
                settingsFresh = true
            }
        } catch {
            // Keep existing state; unread settings refuse PUT until a read lands.
        }
    }

    func updateNotification(_ transform: (CommonNotificationSettings) -> CommonNotificationSettings) async {
        guard settingsFresh else {
            message = Self.notificationSaveFailed
            await refreshNotificationSettings()
            return
        }

        let previous = settings
        let next = transform(previous)
        settings = next

        do {
            let saved = try await service.updateNotificationSettings(next)
            writeCount &+= 1
            settings = saved
            settingsFresh = true
        } catch is CancellationError {
            writeCount &+= 1
            settings = previous
            settingsFresh = false
        } catch let error as APIError {
            writeCount &+= 1
            let isClientRefusal = error.status.map { (400...499).contains($0) } ?? false
            settings = previous
            settingsFresh = isClientRefusal
            message = Self.notificationSaveFailed
            if !isClientRefusal {
                await refreshNotificationSettings()
            }
        } catch {
            writeCount &+= 1
            settings = previous
            settingsFresh = false
            message = Self.notificationSaveFailed
            await refreshNotificationSettings()
        }
    }

    func refreshCache() {
        cacheBytes = Self.directorySize(at: cacheDirectory)
    }

    func clearCache() async {
        urlCache.removeAllCachedResponses()
        let dir = cacheDirectory
        await Task.detached(priority: .utility) {
            Self.removeContents(of: dir)
        }.value
        refreshCache()
    }

    func logout(onSignedOut: () -> Void, onUnavailable: () -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        do {
            try await service.logout()
            onSignedOut()
        } catch is CancellationError {
            return
        } catch {
            onUnavailable()
        }
    }

    static func switchTarget(for role: AccountRole?) -> AccountRole? {
        switch role {
        case .creator: return .provider
        case .provider: return .creator
        case nil: return nil
        }
    }

    nonisolated private static func directorySize(at url: URL?) -> Int64 {
        guard let url else { return 0 }
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else {
                continue
            }
            total += Int64(size)
        }
        return total
    }

    nonisolated private static func removeContents(of url: URL?) {
        guard let url else { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else {
            return
        }
        for item in items {
            try? fm.removeItem(at: item)
        }
    }
}

// MARK: - AccountInfoViewModel

@MainActor
@Observable
final class AccountInfoViewModel {
    enum UIEvent: Equatable, Sendable {
        case passwordChanged
        case withdrawBlocked
        case withdrawWrongPassword
        case withdrawUnavailable
        case withdrawn
    }

    private let service: any AccountServiceProtocol

    private(set) var profile: CommonMyProfile
    private(set) var busy: Bool = false
    var passwordError: String?
    var event: UIEvent?

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = LiveAccountService()
    ) {
        self.profile = profile
        self.service = service
    }

    func clearPasswordError() {
        passwordError = nil
    }

    func consumeEvent() {
        event = nil
    }

    func syncProfile(_ updated: CommonMyProfile) {
        profile = updated
    }

    func changePassword(current: String, new: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        do {
            try await service.changePassword(current: current, new: new)
            event = .passwordChanged
        } catch is CancellationError {
            return
        } catch AccountServiceError.fieldError(_, let message) {
            passwordError = message
        } catch let error as APIError {
            let mapped = LiveAccountService.mapPasswordError(error)
            if case AccountServiceError.fieldError(_, let message) = mapped {
                passwordError = message
            } else {
                passwordError = "비밀번호를 바꾸지 못했어요. 잠시 뒤 다시 시도해 주세요."
            }
        } catch {
            passwordError = "비밀번호를 바꾸지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    func withdraw(password: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        let result = await service.withdraw(password: password)
        switch result {
        case .accepted:
            event = .withdrawn
        case .blockedByReservation:
            event = .withdrawBlocked
        case .wrongPassword:
            event = .withdrawWrongPassword
        case .unavailable:
            event = .withdrawUnavailable
        }
    }
}

// MARK: - ProfileViewModel

@MainActor
@Observable
final class ProfileViewModel {
    static let photoChanged = "프로필 사진을 바꿨어요"
    static let photoRemoved = "프로필 사진을 삭제했어요"
    static let photoLimits = "JPG·PNG·WEBP 사진을 5MB 이하로 올려 주세요"
    static let photoChangeFailed = "사진을 바꾸지 못했어요. 잠시 뒤 다시 시도해 주세요"
    static let photoRemoveFailed = "사진을 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요"

    private let service: any AccountServiceProtocol
    private let onProfileUpdated: (CommonMyProfile) -> Void

    private(set) var profile: CommonMyProfile
    private(set) var busy: Bool = false

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = LiveAccountService(),
        onProfileUpdated: @escaping (CommonMyProfile) -> Void = { _ in }
    ) {
        self.profile = profile
        self.service = service
        self.onProfileUpdated = onProfileUpdated
    }

    static func photoResultTone(_ text: String) -> DsToastTone {
        (text == photoChanged || text == photoRemoved) ? .success : .error
    }

    func syncProfile(_ updated: CommonMyProfile) {
        profile = updated
    }

    func changePhoto(_ data: Data, onResult: @escaping (String) -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        do {
            let updated = try await service.uploadProfileImage(data, roleFallback: profile.role)
            profile = updated
            onProfileUpdated(updated)
            onResult(Self.photoChanged)
        } catch is CancellationError {
            return
        } catch {
            onResult(Self.breaksPhotoLimits(error) ? Self.photoLimits : Self.photoChangeFailed)
        }
    }

    func removePhoto(onResult: @escaping (String) -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        do {
            let updated = try await service.deleteProfileImage(roleFallback: profile.role)
            profile = updated
            onProfileUpdated(updated)
            onResult(Self.photoRemoved)
        } catch is CancellationError {
            return
        } catch {
            onResult(Self.breaksPhotoLimits(error) ? Self.photoLimits : Self.photoRemoveFailed)
        }
    }

    static func breaksPhotoLimits(_ error: Error) -> Bool {
        if let accountError = error as? AccountServiceError, accountError == .photoLimitExceeded {
            return true
        }
        guard let apiError = error as? APIError else { return false }
        if apiError.status == 413 { return true }
        let code = apiError.body?.code ?? ""
        return ["FILE_TOO_LARGE", "UNSUPPORTED_FILE_TYPE", "INVALID_FILE_TYPE", "FILE_REQUIRED"].contains(code)
    }
}
