import Foundation

/// Composition root: the only place Presentation gets concrete Infrastructure from.
/// Views and ViewModels depend on the service protocols; tests inject their own.
enum AppServices {
    static var apiClient: APIClient { .shared }

    static var auth: any AuthServicing {
        #if DEBUG
        MockAuthService()
        #else
        LiveAuthService()
        #endif
    }

    static var account: any AccountServiceProtocol { LiveAccountService() }
    static var activity: any ActivityServiceProtocol { LiveActivityService() }
    static var chat: any ChatServiceProtocol { LiveChatService() }
    static var community: any CommunityServiceProtocol { LiveCommunityService() }
    static var photoRecord: any PhotoRecordServiceProtocol { LivePhotoRecordService() }
    static var support: any CommonSupportServiceProtocol { LiveSupportService() }
}
