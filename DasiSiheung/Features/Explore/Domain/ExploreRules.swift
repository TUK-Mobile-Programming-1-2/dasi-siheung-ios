import Foundation

enum ExploreDate {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        calendar.locale = Locale(identifier: "ko_KR")
        return calendar
    }()
    static var today: Date { calendar.startOfDay(for: Date()) }
    static func adding(_ days: Int, to day: Date) -> Date { calendar.date(byAdding: .day, value: days, to: day)! }
    static func format(_ day: Date, _ format: String = "yyyy-MM-dd") -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: day)
    }
    static func parse(_ text: String) -> Date? {
        let fields = text.split(separator: "-", omittingEmptySubsequences: false)
        guard fields.map(\.utf8.count) == [4, 2, 2],
            fields.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
            let year = Int(fields[0]), let month = Int(fields[1]), let day = Int(fields[2]),
            let date = calendar.date(from: DateComponents(year: year, month: month, day: day))
        else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard parts.year == year, parts.month == month, parts.day == day else { return nil }
        return date
    }
    static func ago(_ raw: String?, now: Date = Date()) -> String {
        guard let raw else { return "" }
        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.timeZone = calendar.timeZone
        local.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let iso = ISO8601DateFormatter()
        var date = iso.date(from: raw)
        iso.formatOptions.insert(.withFractionalSeconds)
        date = date ?? iso.date(from: raw) ?? local.date(from: String(raw.prefix(19)))
        guard let date else { return "" }
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(seconds / 60)분 전" }
        if seconds < 86400 { return "\(seconds / 3600)시간 전" }
        if seconds < 7 * 86400 { return "\(seconds / 86400)일 전" }
        return format(date, "yyyy.MM.dd")
    }
}

struct RentalPeriod: Codable, Hashable {
    var start: Date
    var end: Date
    var days: Int { (ExploreDate.calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1 }
    var short: String { "\(ExploreDate.format(start, "MM.dd")) ~ \(ExploreDate.format(end, "MM.dd")) · \(days)일" }
    var homeLabel: String { "\(ExploreDate.format(start, "M.d E")) – \(ExploreDate.format(end, "M.d E")) · \(days)일" }
    var applyLabel: String {
        "\(ExploreDate.format(start, "yyyy.MM.dd")) ~ \(ExploreDate.format(end, "MM.dd")) (\(days)일)"
    }
    static func weekend(today: Date = ExploreDate.today) -> Self {
        let weekday = ExploreDate.calendar.component(.weekday, from: today)
        let start = ExploreDate.adding(weekday == 7 ? 7 : 7 - weekday, to: today)
        return Self(start: start, end: ExploreDate.adding(2, to: start))
    }
    func searchable(today: Date = ExploreDate.today) -> Bool {
        start >= today && start <= end && end <= ExploreDate.adding(90, to: today)
    }
    func valid(today: Date = ExploreDate.today, latest: Date, available: Set<Date>?) -> Bool {
        guard start >= today, end <= latest, (1...30).contains(days) else { return false }
        guard let available else { return true }
        return (0..<days).allSatisfy { available.contains(ExploreDate.adding($0, to: start)) }
    }
}

enum ExploreRegion: String, CaseIterable, Codable {
    case baegot = "BAEGOT"
    case jeongwang = "JEONGWANG"
    case geobukseom = "GEOBUKSEOM"
    var label: String {
        switch self {
        case .baegot: "배곧"
        case .jeongwang: "정왕"
        case .geobukseom: "거북섬"
        }
    }
    var neighborhoodLabel: String {
        switch self {
        case .baegot: "배곧동"
        case .jeongwang: "정왕동"
        case .geobukseom: "거북섬"
        }
    }
    init(server: String?) { self = Self(rawValue: server ?? "") ?? .baegot }
}

enum ExploreActivity: String, CaseIterable, Codable {
    case popup = "POPUP_STORE"
    case exhibit = "EXHIBITION"
    case experience = "EXPERIENCE"
    case workshop = "CLASS"
    case meetup = "MEETING"
    var label: String {
        switch self {
        case .popup: "팝업"
        case .exhibit: "전시"
        case .experience: "체험 행사"
        case .workshop: "클래스·워크숍"
        case .meetup: "모임"
        }
    }
    var symbol: String {
        switch self {
        case .popup: "storefront"
        case .exhibit: "photo.artframe"
        case .experience: "party.popper"
        case .workshop: "paintbrush"
        case .meetup: "person.2"
        }
    }
}

extension ReviewDTO {
    var reviewActivity: ExploreActivity? {
        activityType.flatMap(ExploreActivity.init(rawValue:))
    }

    var usagePeriodLabel: String? {
        guard let startDate, let endDate,
              let start = ExploreDate.parse(startDate), let end = ExploreDate.parse(endDate),
              start <= end else { return nil }
        let first = ExploreDate.format(start, "yyyy.MM.dd")
        return start == end ? first : "\(first) ~ \(ExploreDate.format(end, "yyyy.MM.dd"))"
    }

    func matches(activity: ExploreActivity?, keyword: String) -> Bool {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return (activity == nil || reviewActivity == activity)
            && (query.isEmpty || content.localizedCaseInsensitiveContains(query))
    }
}

enum ExploreFormat {
    static func won(_ price: Int) -> String { price.formatted(.number.locale(Locale(identifier: "ko_KR"))) + "원" }
    static func price(_ value: Int) -> String { value > 0 ? won(value) : "가격 문의" }
    static func priceMarkerText(_ price: Int) -> String {
        guard price > 0 else { return "요금 문의" }
        if price < 10_000 { return won(price) }
        if price.isMultiple(of: 10_000) { return "\(price / 10_000)만원" }
        return String(format: "%.1f만원", locale: Locale(identifier: "en_US_POSIX"), Double(price) / 10_000)
    }
    static func media(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmed, !raw.isEmpty,
            let url = URL(string: raw, relativeTo: AppConfig.apiBaseURL)?.absoluteURL,
            ["http", "https"].contains(url.scheme?.lowercased())
        else { return nil }
        return url
    }
    static func shareURL(_ id: Int64) -> URL? { id > 0 ? URL(string: "dasi-siheung://space/\(id)") : nil }
    static func shareText(_ space: SpaceDetailDTO) -> String {
        "\(space.title) · 다시, 시흥\n\(space.fullAddress)\n\niOS 다시, 시흥 앱에서 이용자 계정으로 열 수 있어요."
    }
    static let facilities = [
        "WIFI": "와이파이", "ELECTRICITY": "전기", "WATER": "수도", "RESTROOM": "화장실",
        "AIR_CONDITIONER": "냉방", "HEATING": "난방", "PARKING": "주차", "TABLE_CHAIR": "테이블·의자",
        "DISPLAY_SHELF": "진열대", "SINK": "싱크대", "SIGNBOARD": "간판 설치",
    ]
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func limitedUTF16(_ limit: Int) -> String {
        guard utf16.count > limit else { return self }
        var result = ""
        var length = 0
        for character in self {
            length += String(character).utf16.count
            if length > limit { break }
            result.append(character)
        }
        return result
    }
}

extension SpaceDetailDTO {
    var fullAddress: String {
        [address, buildingName, unitNumber].compactMap { $0?.trimmed }.filter { !$0.isEmpty }.joined(separator: " ")
    }
    var openDays: Set<Date> { Set(availableDates.compactMap(ExploreDate.parse)) }
    var peopleLimit: Int { min(200, (maxCapacity ?? 0) > 0 ? maxCapacity! : 200) }
    var acceptsPrice: Bool { priceNegotiable && dailyPrice > 0 }
    var isOpen: Bool { status == nil || status == "PUBLISHED" }
}

enum ExploreChatReference: Hashable {
    case space(Int64)
    case application(Int64)
    case conversation(Int64)
    var ref: String {
        switch self {
        case .space(let id): "space-\(id)"
        case .application(let id): "application-\(id)"
        case .conversation(let id): String(id)
        }
    }
}

struct ExploreFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
