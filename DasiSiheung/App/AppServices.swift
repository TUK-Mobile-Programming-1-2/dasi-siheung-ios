import Foundation

/// Composition root for the service protocols that Presentation and Application depend on.
/// Views and ViewModels take the protocols as default arguments from here; tests inject their own.
///
/// Each service property returns a new instance per access, so read it once when a view and its
/// ViewModel must share one. `apiClient` is the exception: it is the shared singleton, not an
/// isolated client.
///
/// Not everything goes through here yet: `ThemeModeStore.shared`, `UserDefaultsRoleStore` and
/// `UnreadBadgeStore` are still created where they are used.
enum AppServices {
    static var apiClient: APIClient { .shared }

    static var auth: any AuthServicing { LiveAuthService() }

    static var account: any AccountServiceProtocol { LiveAccountService() }
    static var activity: any ActivityServiceProtocol { LiveActivityService() }
    static var chat: any ChatServiceProtocol { LiveChatService() }
    static var community: any CommunityServiceProtocol { LiveCommunityService() }
    static var photoRecord: any PhotoRecordServiceProtocol { LivePhotoRecordService() }
    static var support: any CommonSupportServiceProtocol { LiveSupportService() }
}
