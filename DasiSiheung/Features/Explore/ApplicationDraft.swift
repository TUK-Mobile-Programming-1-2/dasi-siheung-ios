import Foundation

struct ApplicationDraft: Codable, Equatable {
    var period: RentalPeriod?
    var people = 1
    var activity: ExploreActivity?
    var noticeChecked = false
    var purpose = ""
    var visitors = ""
    var equipment = ""
    var plan = ""
    var price = ""

    var amount: Int? { Int(price.trimmed.replacingOccurrences(of: ",", with: "")) }
    func headcount(capacity: Int?) -> Int {
        min(max(1, people), min(200, capacity.flatMap { $0 > 0 ? $0 : nil } ?? 200))
    }
    func attendanceRows(capacity: Int?) -> [(String, String)] {
        var rows = [("동시 이용 인원", "\(headcount(capacity: capacity))명")]
        if !visitors.trimmed.isEmpty { rows.append(("예상 방문 인원", visitors.trimmed)) }
        return rows
    }
    func submittedPlan(negotiable: Bool) -> String {
        var text = plan.trimmed.isEmpty ? purpose : plan
        if !visitors.trimmed.isEmpty { text += "\n예상 방문객: \(visitors.trimmed)" }
        if !(negotiable && (amount ?? 0) > 0) && !equipment.trimmed.isEmpty { text += "\n필요 비품: \(equipment.trimmed)" }
        return text
    }

    func formErrors(negotiable: Bool, maxTotal: Int) -> [String: String] {
        var errors: [String: String] = [:]
        if !noticeChecked { errors["notice"] = "안내를 확인해 주세요" }
        if purpose.trimmed.isEmpty { errors["purpose"] = "활동 분류와 목적을 적어 주세요" }
        if purpose.utf16.count > 40 { errors["purpose"] = "목적은 40자까지 쓸 수 있어요" }
        if visitors.utf16.count > 40 { errors["visitors"] = "예상 방문 인원은 40자까지 쓸 수 있어요" }
        if equipment.utf16.count > 100 { errors["equipment"] = "추가 비품은 100자까지 쓸 수 있어요" }
        if plan.trimmed.isEmpty {
            errors["plan"] = "활동 계획서를 적어 주세요"
        } else if submittedPlan(negotiable: negotiable).utf16.count > 2000 {
            switch (!visitors.trimmed.isEmpty, !equipment.trimmed.isEmpty && !(negotiable && (amount ?? 0) > 0)) {
            case (true, true): errors["plan"] = "활동 계획서와 예상 방문 인원, 추가 비품을 합쳐 2,000자까지 쓸 수 있어요"
            case (true, false): errors["plan"] = "활동 계획서와 예상 방문 인원을 합쳐 2,000자까지 쓸 수 있어요"
            case (false, true): errors["plan"] = "활동 계획서와 추가 비품을 합쳐 2,000자까지 쓸 수 있어요"
            case (false, false): errors["plan"] = "활동 계획서는 2,000자까지 쓸 수 있어요"
            }
        }
        if negotiable {
            if price.trimmed.isEmpty {
                errors["price"] = "희망 대관료를 적어 주세요"
            } else if (amount ?? 0) <= 0 {
                errors["price"] = "1원 이상의 금액을 적어 주세요"
            } else if let amount, amount > maxTotal {
                errors["price"] = "등록가(\(ExploreFormat.won(maxTotal))) 이하로 적어 주세요"
            }
        }
        return errors
    }

    func request(space: SpaceDetailDTO, today: Date = ExploreDate.today) throws -> ApplicationRequest {
        guard space.isOpen else { throw ExploreFailure("현재 신청을 받을 수 없는 공간이에요.") }
        let latest = ExploreDate.calendar.date(byAdding: .month, value: 6, to: today)!
        guard let period, period.valid(today: today, latest: latest, available: space.openDays) else {
            throw ExploreFailure("고른 기간에 예약할 수 없는 날짜가 포함돼 있어요.")
        }
        let errors = formErrors(negotiable: space.acceptsPrice, maxTotal: space.dailyPrice * period.days)
        if let key = ["notice", "purpose", "visitors", "plan", "equipment", "price"].first(where: { errors[$0] != nil })
        {
            throw ExploreFailure(errors[key]!)
        }
        let allowed = ExploreActivity.allCases.filter {
            space.activityTypes.isEmpty || space.activityTypes.contains($0.rawValue)
        }
        let chosen =
            activity.flatMap { allowed.contains($0) ? $0 : nil }
            ?? allowed.first(where: { purpose.contains($0.label) })
            ?? space.activityTypes.compactMap(ExploreActivity.init(rawValue:)).first ?? .popup
        let offer = space.acceptsPrice ? amount : nil
        return ApplicationRequest(
            spaceId: space.id, activityType: chosen.rawValue, activityTitle: purpose,
            plan: submittedPlan(negotiable: space.acceptsPrice), headcount: headcount(capacity: space.maxCapacity),
            startDate: ExploreDate.format(period.start), endDate: ExploreDate.format(period.end),
            offerAmount: offer,
            offerMessage: offer != nil && !equipment.trimmed.isEmpty ? "필요 비품: \(equipment.trimmed)" : nil)
    }
}

struct ApplicationDraftStore {
    var defaults = UserDefaults.standard
    func save(_ draft: ApplicationDraft, member: Int64, space: Int64, now: Date = Date()) throws {
        let stored = AccountStateCleaner.StoredDraft(savedAt: now, payload: try JSONEncoder().encode(draft))
        defaults.set(try JSONEncoder().encode(stored), forKey: "draft_\(member)_\(space)")
    }
    func load(member: Int64, space: Int64, today: Date = ExploreDate.today) throws -> ApplicationDraft? {
        let key = "draft_\(member)_\(space)"
        guard let data = defaults.data(forKey: key) else { return nil }
        let stored = try JSONDecoder().decode(AccountStateCleaner.StoredDraft.self, from: data)
        guard !stored.isExpired else {
            defaults.removeObject(forKey: key)
            return nil
        }
        var draft = try JSONDecoder().decode(ApplicationDraft.self, from: stored.payload)
        if let period = draft.period, period.start < today { draft.period = nil }
        return draft
    }
    func remove(member: Int64, space: Int64) { defaults.removeObject(forKey: "draft_\(member)_\(space)") }
}

enum ApplicationStage: String, CaseIterable {
    case reviewing = "검토 중"
    case confirmed = "예약 확정"
    case completed = "이용 완료"
    case rejected = "신청 거절"
    case canceled = "취소"
    case autoClosed = "자동 마감"
}
extension ApplicationDTO {
    func stage(today: Date = ExploreDate.today) -> ApplicationStage {
        switch status {
        case "APPROVED": return (ExploreDate.parse(endDate) ?? today) < today ? .completed : .confirmed
        case "REJECTED": return .rejected
        case "CANCELLED": return .canceled
        case "CLOSED": return .autoClosed
        default: return .reviewing
        }
    }
    var awaitingMyAnswer: Bool {
        status == "PENDING" && (negotiationStatus == "WAITING_APPLICANT" || respondingSide == "APPLICANT")
    }
    var canCounterOffer: Bool {
        status == "PENDING"
            && (awaitingMyAnswer || negotiationStatus == "OFFER_REJECTED" || offerableSides.contains("APPLICANT"))
    }
    func allowsReservationCancellation(today: Date = ExploreDate.today) -> Bool {
        guard let start = ExploreDate.parse(startDate) else { return false }
        return start >= ExploreDate.adding(3, to: today)
    }
}

func applyErrorMessage(_ error: Error) -> String {
    guard let failure = error as? APIError else { return error.localizedDescription }
    if let reason = failure.body?.fieldErrors?.compactMap(\.reason).first(where: { !$0.trimmed.isEmpty }) {
        return reason
    }
    switch failure.body?.code {
    case "ACTIVITY_NOT_ALLOWED": return "이 공간에서 허용하지 않는 활동 유형이에요. 활동 목적을 다시 확인해 주세요."
    case "PRICE_NEGOTIATION_NOT_ALLOWED": return "가격 협의를 받지 않는 공간이에요. 정가로 다시 신청해 주세요."
    case "INVALID_OFFER_PRICE": return failure.body?.message ?? "희망 대관료는 등록가 이하의 금액이어야 해요."
    case "HEADCOUNT_EXCEEDS_CAPACITY": return "동시 이용 인원이 공간 최대 수용 인원을 넘었어요."
    case "PERIOD_NOT_AVAILABLE": return "고른 기간에 예약할 수 없는 날짜가 포함돼 있어요."
    case "SPACE_NOT_AVAILABLE", "SPACE_PAUSED", "SPACE_NOT_FOUND": return "현재 신청을 받을 수 없는 공간이에요."
    default: return failure.kind == .network ? "연결이 끊어졌어요.\n입력한 내용은 그대로 남아 있어요." : failure.localizedDescription
    }
}
