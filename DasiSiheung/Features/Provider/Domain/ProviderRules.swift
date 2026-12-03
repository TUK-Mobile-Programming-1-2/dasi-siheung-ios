import Foundation

enum ProviderSpaceStatus: String {
    case published = "PUBLISHED", pending = "PENDING_REVIEW", revision = "REVISION_REQUESTED"
    case onHold = "ON_HOLD", paused = "PAUSED", hidden = "HIDDEN"

    var title: String {
        switch self {
        case .published: "공개 중"
        case .pending: "검수 중"
        case .revision: "보완 요청"
        case .onHold: "검수 보류"
        case .paused: "공개 중단"
        case .hidden: "비공개"
        }
    }

    var inReview: Bool { self == .pending || self == .revision || self == .onHold }

    var action: String? {
        switch self {
        case .published: "공개 중단"
        case .paused: "공개 재개"
        case .revision, .onHold: "재검수 요청"
        default: nil
        }
    }

    func endpoint(_ id: Int64) -> Endpoint<ProviderSpaceResponse>? {
        switch self {
        case .published: Endpoints.pause(spaceId: id)
        case .paused: Endpoints.resume(spaceId: id)
        case .revision, .onHold: Endpoints.resubmit(spaceId: id)
        default: nil
        }
    }
}

enum ProviderRequestStatus: String, CaseIterable {
    case pending = "PENDING", approved = "APPROVED", rejected = "REJECTED"
    case cancelled = "CANCELLED", closed = "CLOSED"

    static func displayed(_ status: String, startDate: String, today: Date = ExploreDate.today) -> Self? {
        if status == pending.rawValue, let start = ExploreDate.parse(startDate), start < today {
            return .closed
        }
        return Self(rawValue: status)
    }

    var title: String {
        switch self {
        case .pending: "검토 전"
        case .approved: "예약 확정"
        case .rejected: "거절"
        case .cancelled: "신청 취소"
        case .closed: "자동 마감"
        }
    }
}

enum ProviderRules {
    static func matches(_ value: String, _ pattern: String) -> Bool {
        value.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil
    }

    static func coordinate(_ value: String, limit: Double) -> Double? {
        guard matches(value, #"-?[0-9]{1,3}(\.[0-9]{1,20})?"#),
              let number = Double(value), (-limit...limit).contains(number) else { return nil }
        return number
    }

    static func area(_ value: String) -> Decimal? {
        guard matches(value, #"[0-9]{1,6}(\.[0-9]{1,2})?"#),
              let number = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")),
              number >= 1 else { return nil }
        return number
    }

    static func number(_ value: String) -> Int? {
        guard matches(value, "[0-9]+") else { return nil }
        return Int(value)
    }

    static func dates(from first: Date, through last: Date) -> [String] {
        let start = ExploreDate.calendar.startOfDay(for: first)
        let end = ExploreDate.calendar.startOfDay(for: last)
        guard start <= end else { return [] }
        return (0...366).map { ExploreDate.adding($0, to: start) }.prefix { $0 <= end }.map { ExploreDate.format($0) }
    }

    static func dateRanges(_ dates: [String]) -> [ClosedRange<Date>] {
        var ranges: [ClosedRange<Date>] = []
        for day in Set(dates.compactMap(ExploreDate.parse)).sorted() {
            if let last = ranges.last, ExploreDate.adding(1, to: last.upperBound) == day {
                ranges[ranges.count - 1] = last.lowerBound...day
            } else {
                ranges.append(day...day)
            }
        }
        return ranges
    }

    static func dateLabel(_ range: ClosedRange<Date>) -> String {
        let start = ExploreDate.format(range.lowerBound, "yyyy.MM.dd")
        return range.lowerBound == range.upperBound ? start : "\(start) ~ \(ExploreDate.format(range.upperBound, "yyyy.MM.dd"))"
    }

    static func overlap(_ target: ApplicationDTO, _ other: ApplicationSummaryDTO) -> String? {
        guard target.id != other.id, target.space?.id == other.spaceId,
              let first = ExploreDate.parse(target.startDate), let last = ExploreDate.parse(target.endDate),
              let otherFirst = ExploreDate.parse(other.startDate), let otherLast = ExploreDate.parse(other.endDate),
              first <= last, otherFirst <= otherLast, otherFirst <= last, first <= otherLast else { return nil }
        return otherFirst <= first && last <= otherLast ? "전체 겹침" : "부분 겹침"
    }

    static func approvalError(
        _ target: ApplicationDTO,
        requests: [ApplicationSummaryDTO],
        blocked: Bool,
        today: Date = ExploreDate.today
    ) -> String? {
        if target.providerStatus(today: today) != .pending { return "이미 처리된 신청이에요" }
        if blocked { return "차단한 신청자의 신청은 승인할 수 없어요" }
        if !["NONE", "AGREED", "OFFER_REJECTED"].contains(target.negotiationStatus) {
            return "가격 협의가 끝나야 승인할 수 있어요"
        }
        if let booking = requests.first(where: { $0.status == "APPROVED" && overlap(target, $0) != nil }) {
            return "\(booking.applicantName) 님의 확정 예약과 날짜가 겹쳐 승인할 수 없어요"
        }
        return nil
    }

    static func offerError(_ input: String, ceiling: Int) -> String? {
        guard let amount = number(input) else {
            return matches(input, "[0-9]+") ? "제안 금액은 정가 합계 이하로 입력해 주세요" : "제안 금액을 1원 이상 숫자로 입력해 주세요"
        }
        if amount < 1 { return "제안 금액을 1원 이상 숫자로 입력해 주세요" }
        return amount > ceiling ? "제안 금액은 정가 합계 이하로 입력해 주세요" : nil
    }

    static func refused(_ error: Error) -> Bool {
        (error as? APIError)?.isDefiniteWriteRejection == true
    }

    static func message(_ error: Error, mutation: Bool = false) -> String {
        guard let api = error as? APIError else { return error.localizedDescription }
        if mutation && !refused(error) { return "처리 결과를 확인하지 못했어요. 목록을 확인해 주세요" }
        if api.status == 401 {
            return mutation ? "로그인을 다시 확인했어요. 한 번 더 시도해 주세요" : "로그인을 확인하지 못했어요. 다시 시도해 주세요"
        }
        if api.status == 403 { return api.body?.message ?? "이 계정으로는 제공자 정보를 관리할 수 없어요" }
        if let field = api.body?.fieldErrors?.first, let reason = field.reason {
            let labels = [
                "title": "공간명", "description": "공간 소개", "rules": "이용 수칙", "address": "도로명 주소",
                "buildingName": "건물 이름", "unitNumber": "호실", "latitude": "위도", "longitude": "경도",
                "areaSqm": "전용 면적", "buildingUse": "건축물 용도", "buildingUseEtc": "기타 건축물 용도",
                "commercialTheme": "상권 테마", "dailyPrice": "기본 요금", "facilities": "보유 시설",
                "activityTypes": "허용 활동", "availableDates": "이용 가능 날짜", "maxCapacity": "최대 수용 인원",
                "equipment": "비품", "equipmentNamesUnique": "비품", "priceNegotiable": "가격 협의"
            ]
            let key = field.field ?? ""
            let segments = key.split(whereSeparator: { "[].".contains($0) })
            if segments.count == 3, segments[0] == "equipment", let index = Int(segments[1]), (0...999).contains(index) {
                return "\(index + 1)번째 비품 \(segments[2] == "name" ? "이름" : "수량"): \(reason)"
            }
            return "\(labels[key] ?? "입력값"): \(reason)"
        }
        switch api.body?.code {
        case "INVALID_FILE_TYPE": return "파일 형식을 확인해 주세요"
        case "FILE_TOO_LARGE": return "파일 용량을 확인해 주세요"
        default: return api.localizedDescription
        }
    }
}

extension ApplicationSummaryDTO {
    var providerStatus: ProviderRequestStatus? {
        providerStatus(today: ExploreDate.today)
    }

    func providerStatus(today: Date = ExploreDate.today) -> ProviderRequestStatus? {
        ProviderRequestStatus.displayed(status, startDate: startDate, today: today)
    }

    var confirmedPeriod: ClosedRange<Date>? {
        guard status == ProviderRequestStatus.approved.rawValue,
              let start = ExploreDate.parse(startDate), let end = ExploreDate.parse(endDate),
              start <= end else { return nil }
        return start...end
    }
}

extension ApplicationDTO {
    var providerStatus: ProviderRequestStatus? {
        providerStatus(today: ExploreDate.today)
    }

    func providerStatus(today: Date = ExploreDate.today) -> ProviderRequestStatus? {
        ProviderRequestStatus.displayed(status, startDate: startDate, today: today)
    }

    var providerAnswersOffer: Bool {
        providerAnswersOffer(today: ExploreDate.today)
    }

    func providerAnswersOffer(today: Date = ExploreDate.today) -> Bool {
        providerStatus(today: today) == .pending && negotiationStatus == "WAITING_PROVIDER"
            && respondingSide == "PROVIDER" && pendingOfferAmount != nil
    }

    var providerCanOffer: Bool {
        providerCanOffer(today: ExploreDate.today)
    }

    func providerCanOffer(today: Date = ExploreDate.today) -> Bool {
        providerStatus(today: today) == .pending && listTotalPrice > 0
            && !["WAITING_APPLICANT"].contains(negotiationStatus)
            && ["NONE", "AGREED", "WAITING_PROVIDER", "OFFER_REJECTED"].contains(negotiationStatus)
            && (providerAnswersOffer(today: today) || negotiationStatus == "OFFER_REJECTED" || offerableSides.contains("PROVIDER"))
    }
}
