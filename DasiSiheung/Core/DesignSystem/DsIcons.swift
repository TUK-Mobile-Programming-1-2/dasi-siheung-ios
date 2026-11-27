import SwiftUI

enum DsIconName: String, CaseIterable, Sendable {
    case back
    case bell
    case block
    case calendar
    case camera
    case catExhibit
    case catLecture
    case catMap
    case catMeetup
    case catOutdoor
    case catParty
    case catPhoto
    case catPopup
    case catPractice
    case catWorkshop
    case chat
    case check
    case chevronDown
    case chevronRight
    case close
    case device
    case doc
    case edit
    case favPhoto
    case file
    case filter
    case flag
    case gear
    case gps
    case heart
    case heartFill
    case help
    case image
    case info
    case list
    case lock
    case map
    case mega
    case minus
    case more
    case navActivity
    case navChat
    case navCommunity
    case navHome
    case navMy
    case navRequests
    case navSpace
    case party
    case pencil
    case person
    case pin
    case plus
    case search
    case send
    case share
    case shield
    case star
    case starFill
    case tag
    case trash
    case upload
    case user
    case wifiOff
    case alert

    var drawableName: String {
        switch self {
        case .back: return "ic_back"
        case .bell: return "ic_bell"
        case .block: return "ic_block"
        case .calendar: return "ic_calendar"
        case .camera: return "ic_camera"
        case .catExhibit: return "ic_cat_exhibit"
        case .catLecture: return "ic_cat_lecture"
        case .catMap: return "ic_cat_map"
        case .catMeetup: return "ic_cat_meetup"
        case .catOutdoor: return "ic_cat_outdoor"
        case .catParty: return "ic_cat_party"
        case .catPhoto: return "ic_cat_photo"
        case .catPopup: return "ic_cat_popup"
        case .catPractice: return "ic_cat_practice"
        case .catWorkshop: return "ic_cat_workshop"
        case .chat: return "ic_chat"
        case .check: return "ic_check"
        case .chevronDown: return "ic_chevron_down"
        case .chevronRight: return "ic_chevron_right"
        case .close: return "ic_close"
        case .device: return "ic_device"
        case .doc: return "ic_doc"
        case .edit: return "ic_edit"
        case .favPhoto: return "ic_fav_photo"
        case .file: return "provider_ic_file"
        case .filter: return "ic_filter"
        case .flag: return "ic_flag"
        case .gear: return "ic_gear"
        case .gps: return "ic_gps"
        case .heart: return "ic_heart"
        case .heartFill: return "ic_heart_fill"
        case .help: return "ic_help"
        case .image: return "ic_image"
        case .info: return "ic_info"
        case .list: return "ic_list"
        case .lock: return "ic_lock"
        case .map: return "ic_map"
        case .mega: return "ic_mega"
        case .minus: return "ic_minus"
        case .more: return "ic_more"
        case .navActivity: return "ic_nav_activity"
        case .navChat: return "ic_nav_chat"
        case .navCommunity: return "ic_nav_community"
        case .navHome: return "ic_nav_home"
        case .navMy: return "ic_nav_my"
        case .navRequests: return "provider_ic_nav_requests"
        case .navSpace: return "ic_nav_space"
        case .party: return "signup_ic_party"
        case .pencil: return "ic_pencil"
        case .person: return "ic_person"
        case .pin: return "ic_pin"
        case .plus: return "ic_plus"
        case .search: return "ic_search"
        case .send: return "ic_send"
        case .share: return "ic_share"
        case .shield: return "ic_shield"
        case .star: return "ic_star"
        case .starFill: return "ic_star_fill"
        case .tag: return "ic_tag"
        case .trash: return "ic_trash"
        case .upload: return "provider_ic_upload"
        case .user: return "ic_user"
        case .wifiOff: return "ic_wifi_off"
        case .alert: return "provider_ic_alert"
        }
    }

    var systemName: String {
        switch self {
        case .back: return "chevron.left"
        case .bell: return "bell"
        case .block: return "nosign"
        case .calendar: return "calendar"
        case .camera: return "camera"
        case .catExhibit: return "photo.artframe"
        case .catLecture: return "book"
        case .catMap: return "map"
        case .catMeetup: return "person.2"
        case .catOutdoor: return "sun.max"
        case .catParty: return "party.popper"
        case .catPhoto: return "photo"
        case .catPopup: return "storefront"
        case .catPractice: return "music.note"
        case .catWorkshop: return "hammer"
        case .chat: return "bubble.left"
        case .check: return "checkmark"
        case .chevronDown: return "chevron.down"
        case .chevronRight: return "chevron.right"
        case .close: return "xmark"
        case .device: return "iphone"
        case .doc: return "doc.text"
        case .edit: return "square.and.pencil"
        case .favPhoto: return "heart.fill"
        case .file: return "doc"
        case .filter: return "slider.horizontal.3"
        case .flag: return "flag"
        case .gear: return "gearshape"
        case .gps: return "location"
        case .heart: return "heart"
        case .heartFill: return "heart.fill"
        case .help: return "questionmark.circle"
        case .image: return "photo"
        case .info: return "info.circle"
        case .list: return "list.bullet"
        case .lock: return "lock"
        case .map: return "map"
        case .mega: return "megaphone"
        case .minus: return "minus"
        case .more: return "ellipsis"
        case .navActivity: return "bookmark"
        case .navChat: return "bubble.left.and.bubble.right"
        case .navCommunity: return "newspaper"
        case .navHome: return "house"
        case .navMy: return "person"
        case .navRequests: return "tray.full"
        case .navSpace: return "building.2"
        case .party: return "party.popper"
        case .pencil: return "pencil"
        case .person: return "person.circle"
        case .pin: return "mappin.and.ellipse"
        case .plus: return "plus"
        case .search: return "magnifyingglass"
        case .send: return "paperplane.fill"
        case .share: return "square.and.arrow.up"
        case .shield: return "shield"
        case .star: return "star"
        case .starFill: return "star.fill"
        case .tag: return "tag"
        case .trash: return "trash"
        case .upload: return "arrow.up.doc"
        case .user: return "person"
        case .wifiOff: return "wifi.slash"
        case .alert: return "exclamationmark.triangle"
        }
    }
}

struct DsIcon: View {
    private let name: DsIconName
    private let size: CGFloat
    private let color: Color
    private let accessibilityLabel: String?

    init(
        _ name: DsIconName,
        size: CGFloat = 24,
        color: Color = DsColor.text,
        accessibilityLabel: String? = nil
    ) {
        self.name = name
        self.size = size
        self.color = color
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        let icon = Image(systemName: name.systemName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)

        if let accessibilityLabel {
            icon.accessibilityLabel(accessibilityLabel)
        } else {
            icon.accessibilityHidden(true)
        }
    }
}
