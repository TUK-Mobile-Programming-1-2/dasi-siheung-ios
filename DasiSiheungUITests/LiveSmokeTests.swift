import XCTest

/// Read-only smoke test against the live server using the DEBUG demo accounts.
/// It signs in, walks the tab bar through the accessibility tree and checks that server data renders.
/// It never writes data (no applications, messages or posts). Run with the DasiSiheungUITests scheme.
final class LiveSmokeTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        signOutIfNeeded()
    }

    override func tearDown() {
        signOutIfNeeded()
    }

    func testCreatorTabsAndFaqShowLiveData() {
        signIn(demoChip: "최팝업 (이용자)")
        for tab in ["홈", "동네생활", "채팅", "내 활동", "마이"] {
            XCTAssertTrue(tabButton(tab).exists, "creator tab \(tab) is missing")
        }

        tabButton("채팅").tap()
        XCTAssertTrue(app.staticTexts["채팅"].waitForExistence(timeout: 10))

        tabButton("내 활동").tap()
        XCTAssertTrue(app.staticTexts["내 활동"].waitForExistence(timeout: 10))

        tabButton("마이").tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '자주 묻는 질문'")).firstMatch.tap()
        let question = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Q. '")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 15), "FAQ list did not load from the server")
        XCTAssertFalse(app.staticTexts["자주 묻는 질문은 아직 준비 중이에요."].exists)
    }

    func testProviderTabsShowLiveRequests() {
        signIn(demoChip: "김정왕 (제공자)")
        for tab in ["내 공간", "받은 신청", "채팅", "마이"] {
            XCTAssertTrue(tabButton(tab).exists, "provider tab \(tab) is missing")
        }

        tabButton("받은 신청").tap()
        let pendingFilter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '검토 전'")).firstMatch
        XCTAssertTrue(pendingFilter.waitForExistence(timeout: 15), "received requests did not load")
    }

    func testSettingsHidesPushAndShowsSupportEmail() {
        signIn(demoChip: "최팝업 (이용자)")
        tabButton("마이").tap()
        app.buttons["설정"].tap()

        XCTAssertTrue(app.staticTexts["마케팅 정보 수신"].waitForExistence(timeout: 10))
        // iOS receives no push notifications, so these must stay hidden.
        for hidden in ["푸시 알림", "채팅 알림", "활동 알림", "관심 공간 알림", "방해금지 시간"] {
            XCTAssertFalse(app.staticTexts[hidden].exists, "\(hidden) should be hidden on iOS")
        }

        let supportEmail = app.staticTexts["feca1804@gmail.com"]
        for _ in 0..<6 where !supportEmail.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(supportEmail.isHittable, "support email row is missing from settings")
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
    }

    // MARK: - Helpers

    private func tabButton(_ title: String) -> XCUIElement {
        app.tabBars.buttons[title]
    }

    private func signIn(demoChip: String) {
        let chip = app.buttons[demoChip]
        XCTAssertTrue(chip.waitForExistence(timeout: 15), "login screen with demo accounts not shown")
        chip.tap()
        app.buttons["로그인"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "sign-in did not reach the tab bar")
    }

    /// Leaves the simulator on the login screen so every test starts from the same state.
    private func signOutIfNeeded() {
        guard app.tabBars.firstMatch.waitForExistence(timeout: 5) else { return }
        tabButton("마이").tap()
        app.buttons["설정"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '계정 전환'")).firstMatch.tap()
        app.buttons["전환하기"].tap()
        _ = app.buttons["로그인"].waitForExistence(timeout: 15)
    }
}
