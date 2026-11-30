import MapKit
import XCTest

@testable import DasiSiheung

final class ExploreTests: XCTestCase {
    private let today = ExploreDate.parse("2026-11-26")!
    private func day(_ offset: Int) -> Date { ExploreDate.adding(offset, to: today) }
    private func period(_ start: Int, _ end: Int) -> RentalPeriod { RentalPeriod(start: day(start), end: day(end)) }

    func testReviewActivityAndKeywordUseOnlyRecordedData() {
        let popup = ReviewDTO(
            id: 1, activityType: "POPUP_STORE", startDate: "2026-11-01", endDate: "2026-11-03",
            content: "커피 팝업을 열기 좋았어요"
        )
        let legacy = ReviewDTO(id: 2, activityType: "UNKNOWN", content: "커피를 마셨어요")
        XCTAssertEqual(popup.usagePeriodLabel, "2026.11.01 ~ 2026.11.03")
        XCTAssertTrue(popup.matches(activity: .popup, keyword: " 커피 "))
        XCTAssertFalse(popup.matches(activity: .exhibit, keyword: "커피"))
        XCTAssertFalse(legacy.matches(activity: .popup, keyword: "커피"))
        XCTAssertTrue(legacy.matches(activity: nil, keyword: "커피"))
        XCTAssertNil(legacy.usagePeriodLabel)
    }

    func testSubmittedLengthIncludesOnlyTransmittedPartsAndUsesUTF16() {
        var draft = ApplicationDraft(
            noticeChecked: true, purpose: "팝업", visitors: " 하루 5명 ", equipment: " 의자 ", price: "1,000")
        let suffix = "\n예상 방문객: 하루 5명"
        draft.plan = "😀" + String(repeating: "가", count: 1998 - suffix.utf16.count)
        XCTAssertEqual(draft.submittedPlan(negotiable: true), draft.plan + suffix)
        XCTAssertEqual(draft.submittedPlan(negotiable: true).utf16.count, 2000)
        XCTAssertTrue(draft.formErrors(negotiable: true, maxTotal: 1000).isEmpty)
        draft.plan += "가"
        XCTAssertEqual(
            draft.formErrors(negotiable: true, maxTotal: 1000)["plan"], "활동 계획서와 예상 방문 인원을 합쳐 2,000자까지 쓸 수 있어요")
        XCTAssertTrue(draft.submittedPlan(negotiable: false).hasSuffix("\n필요 비품: 의자"))
        XCTAssertEqual(
            draft.formErrors(negotiable: false, maxTotal: 1000)["plan"], "활동 계획서와 예상 방문 인원, 추가 비품을 합쳐 2,000자까지 쓸 수 있어요")
        draft.visitors = "　"
        draft.plan = String(repeating: "한", count: 2001)
        XCTAssertEqual(
            draft.formErrors(negotiable: false, maxTotal: 1000)["plan"], "활동 계획서와 추가 비품을 합쳐 2,000자까지 쓸 수 있어요")
        draft.equipment = " "
        XCTAssertEqual(draft.formErrors(negotiable: true, maxTotal: 1000)["plan"], "활동 계획서는 2,000자까지 쓸 수 있어요")
        draft.plan = "  "
        XCTAssertEqual(draft.formErrors(negotiable: true, maxTotal: 1000)["plan"], "활동 계획서를 적어 주세요")
        XCTAssertEqual("가😀나".limitedUTF16(2), "가")
    }

    func testNoticeRequiredAndPriceLimits() {
        var draft = ApplicationDraft()
        XCTAssertEqual(
            Set(draft.formErrors(negotiable: true, maxTotal: 15000).keys), ["notice", "purpose", "plan", "price"])
        draft.noticeChecked = true
        draft.purpose = "체험"
        draft.plan = "계획"
        for price in ["0", "-1", "1원", "15,001"] {
            draft.price = price
            XCTAssertNotNil(draft.formErrors(negotiable: true, maxTotal: 15000)["price"])
        }
        draft.price = "15,000"
        XCTAssertTrue(draft.formErrors(negotiable: true, maxTotal: 15000).isEmpty)
        draft.price = ""
        XCTAssertTrue(draft.formErrors(negotiable: false, maxTotal: 0).isEmpty)
    }

    func testSearchWindowCalendarRangeAndBlockedInteriorDay() {
        XCTAssertTrue(period(90, 90).searchable(today: today))
        XCTAssertFalse(period(4, 91).searchable(today: today))
        XCTAssertFalse(period(-1, 3).searchable(today: today))
        XCTAssertFalse(period(5, 4).searchable(today: today))
        XCTAssertTrue(period(0, 29).valid(today: today, latest: day(90), available: nil))
        XCTAssertFalse(period(0, 30).valid(today: today, latest: day(90), available: nil))
        XCTAssertFalse(period(0, 2).valid(today: today, latest: day(90), available: [day(0), day(2)]))
        XCTAssertTrue(period(0, 0).valid(today: today, latest: day(90), available: [today]))
        XCTAssertFalse(period(1, 1).valid(today: today, latest: day(0), available: nil))
        XCTAssertFalse(period(0, 0).valid(today: today, latest: day(90), available: []))
        XCTAssertEqual(RentalPeriod.weekend(today: day(2)).start, day(9))
        XCTAssertEqual(RentalPeriod.weekend(today: today).days, 3)
    }

    func testLatestSpaceDeterminesPayloadAndRejectsClosedDatesAndPause() throws {
        var space = SpaceDetailDTO(
            id: 7, dailyPrice: 500, activityTypes: ["EXHIBITION"], availableDates: ["2026-11-26", "2026-11-27"],
            maxCapacity: 4)
        let draft = ApplicationDraft(
            period: period(0, 1), people: 10, activity: .meetup, noticeChecked: true,
            purpose: "전시", visitors: "50명", equipment: " 의자 ", plan: "계획", price: "1000")
        var body = try draft.request(space: space, today: today)
        XCTAssertEqual(body.activityType, "EXHIBITION")
        XCTAssertEqual(body.headcount, 4)
        XCTAssertEqual(body.startDate, "2026-11-26")
        XCTAssertEqual(body.endDate, "2026-11-27")
        XCTAssertEqual(body.plan, "계획\n예상 방문객: 50명")
        XCTAssertEqual(body.offerMessage, "필요 비품: 의자")
        space.dailyPrice = 0
        body = try draft.request(space: space, today: today)
        XCTAssertNil(body.offerAmount)
        XCTAssertNil(body.offerMessage)
        XCTAssertEqual(body.plan, "계획\n예상 방문객: 50명\n필요 비품: 의자")
        space.status = "PAUSED"
        XCTAssertThrowsError(try draft.request(space: space, today: today))
        space.status = "PUBLISHED"
        space.availableDates.removeLast()
        XCTAssertThrowsError(try draft.request(space: space, today: today))
    }

    func testConfirmationAttendanceMatchesSubmittedCapacity() {
        var draft = ApplicationDraft(people: 300, visitors: " 하루 50명 ")
        XCTAssertEqual(draft.attendanceRows(capacity: 40).map(\.1), ["40명", "하루 50명"])
        XCTAssertEqual(draft.attendanceRows(capacity: nil).map(\.0), ["동시 이용 인원", "예상 방문 인원"])
        XCTAssertEqual(draft.headcount(capacity: 0), 200)
        XCTAssertEqual(draft.headcount(capacity: 250), 200)
        draft.people = -1
        draft.visitors = "　 "
        XCTAssertEqual(draft.attendanceRows(capacity: 3).map(\.1), ["1명"])
    }

    func testManualDraftRoundTripOwnershipAndExpiry() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ApplicationDraftStore(defaults: defaults)
        let draft = ApplicationDraft(period: period(0, 1), people: 3, purpose: "전시")
        try store.save(draft, member: 1, space: 8)
        XCTAssertEqual(try store.load(member: 1, space: 8, today: today), draft)
        XCTAssertNil(try store.load(member: 2, space: 8))
        XCTAssertNil(try store.load(member: 1, space: 9))
        let stale = try store.load(member: 1, space: 8, today: day(1))
        XCTAssertNil(stale?.period)
        XCTAssertEqual(stale?.purpose, "전시")
        try store.save(draft, member: 1, space: 8, now: Date().addingTimeInterval(-30 * 86400))
        XCTAssertNil(try store.load(member: 1, space: 8))
    }

    func testSixStatusesThreeDayBoundaryAndOfferSides() {
        var application = ApplicationDTO(id: 1, startDate: "2026-11-29", endDate: "2026-11-30")
        for (code, expected) in [
            ("PENDING", ApplicationStage.reviewing), ("APPROVED", .confirmed), ("CANCELLED", .canceled),
            ("REJECTED", .rejected), ("CLOSED", .autoClosed),
        ] {
            application.status = code
            XCTAssertEqual(application.stage(today: today), expected)
        }
        application.status = "APPROVED"
        XCTAssertEqual(application.stage(today: day(4)), .confirmed)
        XCTAssertEqual(application.stage(today: day(5)), .completed)
        XCTAssertTrue(application.allowsReservationCancellation(today: today))
        XCTAssertFalse(application.allowsReservationCancellation(today: day(1)))
        application.status = "PENDING"
        XCTAssertFalse(application.canCounterOffer)
        application.respondingSide = "APPLICANT"
        XCTAssertTrue(application.awaitingMyAnswer)
        application.respondingSide = nil
        application.negotiationStatus = "WAITING_APPLICANT"
        XCTAssertTrue(application.canCounterOffer)
        application.negotiationStatus = "OFFER_REJECTED"
        XCTAssertFalse(application.awaitingMyAnswer)
        XCTAssertTrue(application.canCounterOffer)
        application.negotiationStatus = "NONE"
        application.offerableSides = ["APPLICANT"]
        XCTAssertTrue(application.canCounterOffer)
        application.status = "CLOSED"
        XCTAssertFalse(application.canCounterOffer)
    }

    func testFormatsMapCoordinatesAndLinks() async throws {
        XCTAssertEqual(
            [30000, 35000, 9000, 0].map(ExploreFormat.priceMarkerText), ["3만원", "3.5만원", "9,000원", "요금 문의"])
        XCTAssertEqual(ExploreFormat.price(0), "가격 문의")
        XCTAssertEqual(period(0, 2).applyLabel, "2026.11.26 ~ 11.28 (3일)")
        XCTAssertEqual(period(0, 2).short, "11.26 ~ 11.28 · 3일")
        XCTAssertEqual(ExploreDate.ago("2026-11-25T15:00:00Z", now: today.addingTimeInterval(61)), "1분 전")
        XCTAssertEqual(ExploreDate.ago("2026-11-26T00:00:00", now: day(7)), "2026.11.26")
        XCTAssertEqual(ExploreRegion(server: "NEW_REGION"), .baegot)
        XCTAssertNil(ExploreFormat.media(" "))
        XCTAssertEqual(ExploreFormat.media("/uploads/a.jpg")?.path, "/uploads/a.jpg")
        let near = SpaceSummaryDTO(id: 7, latitude: 37.3685, longitude: 126.7270)
        let other = SpaceSummaryDTO(id: 8, latitude: 37.32, longitude: 126.68)
        XCTAssertFalse(ExploreMap.valid(SpaceSummaryDTO(id: 9)))
        XCTAssertEqual(ExploreMap.nearest([other, near], to: ExploreMap.region(.baegot).center), 7)
        let url = try XCTUnwrap(ExploreFormat.shareURL(7))
        let parsed = await AppState.sharedSpaceID(url)
        XCTAssertEqual(parsed, 7)
        XCTAssertNil(ExploreFormat.shareURL(0))
        let space = SpaceDetailDTO(id: 7, title: "공간", address: "배곧로", buildingName: "시흥", unitNumber: "201호")
        XCTAssertEqual(space.fullAddress, "배곧로 시흥 201호")
        XCTAssertTrue(ExploreFormat.shareText(space).contains("iOS"))
        XCTAssertEqual(ExploreChatReference.space(7).ref, "space-7")
    }

    func testSubmissionErrorUsesFieldReasonBeforeCode() {
        let field = APIErrorBody.FieldError(field: "headcount", reason: "최대 4명이에요")
        let failure = APIError(
            kind: .server, status: 400, body: .init(code: "HEADCOUNT_EXCEEDS_CAPACITY", fieldErrors: [field]))
        XCTAssertEqual(applyErrorMessage(failure), "최대 4명이에요")
        XCTAssertEqual(
            applyErrorMessage(APIError(kind: .server, body: .init(code: "PERIOD_NOT_AVAILABLE"))),
            "고른 기간에 예약할 수 없는 날짜가 포함돼 있어요.")
    }

    @MainActor
    func testPaginationStopsAfterFiveDuplicateOrEmptyPages() async {
        let model = ExploreResults()
        await model.next(filter: ExploreFilter()) { _ in
            ExplorePage(items: [SpaceSummaryDTO(id: 7)], total: 3, hasNext: true)
        }
        var pages: [Int] = []
        await model.next(filter: ExploreFilter()) { page in
            pages.append(page)
            return ExplorePage(items: page.isMultiple(of: 2) ? [] : [SpaceSummaryDTO(id: 7)], total: 3, hasNext: true)
        }
        XCTAssertEqual(pages, [1, 2, 3, 4, 5])
        XCTAssertFalse(model.hasNext)
        XCTAssertEqual(model.items.map(\.id), [7])
    }

    @MainActor
    func testInboxRollsBackOnlyUnreadRowsAfterFailure() async throws {
        let inbox = ExploreInboxModel([
            NotificationDTO(id: 1, read: true), NotificationDTO(id: 2), NotificationDTO(id: 3),
        ])
        do {
            try await inbox.mark(nil) {
                XCTAssertTrue(inbox.items.allSatisfy(\.read))
                throw URLError(.notConnectedToInternet)
            }
            XCTFail("Expected failure")
        } catch {}
        XCTAssertEqual(inbox.items.map(\.read), [true, false, false])
        try await inbox.mark(2) {}
        XCTAssertEqual(inbox.items.map(\.read), [true, true, false])
        try await inbox.mark(nil) {}
        XCTAssertTrue(inbox.items.allSatisfy(\.read))
    }

    @MainActor
    func testSearchHistoryResetAndApplicationBackStack() {
        let owner = SessionSnapshot(generation: 1, identity: SessionIdentity(memberID: 7, role: .creator), end: nil)
        let router = AppState(startImmediately: false)
        router.apply(owner)
        let state = ExploreState(api: .init(owner: owner), router: router)
        for i in 0..<12 { state.search("검색 \(i)") }
        state.search(" 검색 7 ")
        XCTAssertEqual(state.recent.count, 10)
        XCTAssertEqual(state.recent.first, "검색 7")
        XCTAssertEqual(Set(state.recent).count, 10)
        state.filter.regions = [.jeongwang]
        var copy = state.filter
        copy.reset()
        XCTAssertEqual(copy, ExploreFilter(keyword: "검색 7"))
        XCTAssertEqual(state.filter.regions, [.jeongwang])
        let far = ExploreDate.adding(91, to: ExploreDate.today)
        state.setDates(RentalPeriod(start: far, end: far))
        state.refreshDates()
        XCTAssertNil(state.filter.period)
        router.homePath = [.list, .spaceDetail(3), .apply(3)]
        state.finishApplication(100, space: 3)
        XCTAssertEqual(router.homePath, [.list, .spaceDetail(3), .application(100)])
    }

    @MainActor
    func testExploreStateStartsUnselectedAndTogglesDatePeopleFilters() {
        let owner = SessionSnapshot(generation: 1, identity: SessionIdentity(memberID: 7, role: .creator), end: nil)
        let router = AppState(startImmediately: false)
        router.apply(owner)
        let state = ExploreState(api: .init(owner: owner), router: router)

        XCTAssertNil(state.filter.period)
        XCTAssertNil(state.filter.people)
        XCTAssertEqual(state.people, 1)

        // setDates validates against the real clock, so build the period from it.
        let realToday = ExploreDate.today
        let nextPeriod = RentalPeriod(start: ExploreDate.adding(1, to: realToday), end: ExploreDate.adding(3, to: realToday))
        state.setDates(nextPeriod)
        XCTAssertEqual(state.filter.period, nextPeriod)
        XCTAssertEqual(state.dates, nextPeriod)

        state.clearDates()
        XCTAssertNil(state.filter.period)

        state.setPeople(12)
        XCTAssertEqual(state.filter.people, 12)
        XCTAssertEqual(state.people, 12)

        state.clearPeople()
        XCTAssertNil(state.filter.people)

        state.setDates(nextPeriod)
        state.refreshDates(today: ExploreDate.adding(2, to: realToday))
        XCTAssertNil(state.filter.period)
    }
}
