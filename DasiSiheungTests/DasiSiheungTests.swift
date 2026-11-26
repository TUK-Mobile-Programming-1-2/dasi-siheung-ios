import XCTest
@testable import DasiSiheung

final class DasiSiheungTests: XCTestCase {
    func testDefaultAPIBaseURLUsesHTTPS() {
        XCTAssertEqual(AppConfig.defaultAPIBaseURL.scheme, "https")
        XCTAssertTrue(AppConfig.defaultAPIBaseURL.absoluteString.hasSuffix("/"))
    }

    func testAccountRolesExist() {
        XCTAssertEqual(AccountRole.allCases, [.creator, .provider])
    }
}
