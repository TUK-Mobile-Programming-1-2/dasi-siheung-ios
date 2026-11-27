import SwiftUI
import UIKit
import XCTest
@testable import DasiSiheung

final class DesignSystemTests: XCTestCase {

    // MARK: - Colors & Contrast

    func testColorPaletteLightAndDarkDistinctTokens() {
        let light = DsColorPalette.light
        let dark = DsColorPalette.dark

        XCTAssertNotEqual(light, dark)
        XCTAssertNotEqual(light.bg, dark.bg)
        XCTAssertNotEqual(light.surface, dark.surface)
        XCTAssertNotEqual(light.surfaceRaised, dark.surfaceRaised)
        XCTAssertNotEqual(light.text, dark.text)
        XCTAssertNotEqual(light.textSub, dark.textSub)
        XCTAssertNotEqual(light.line, dark.line)
        XCTAssertNotEqual(light.lineStrong, dark.lineStrong)
        XCTAssertNotEqual(light.pointTint, dark.pointTint)
        XCTAssertNotEqual(light.pointText, dark.pointText)
        XCTAssertNotEqual(light.danger, dark.danger)
        XCTAssertNotEqual(light.onDanger, dark.onDanger)
        XCTAssertNotEqual(light.toastBg, dark.toastBg)
        XCTAssertNotEqual(light.toastText, dark.toastText)
        XCTAssertNotEqual(light.toastSub, dark.toastSub)
        XCTAssertNotEqual(light.toastLine, dark.toastLine)
        XCTAssertNotEqual(light.scrim, dark.scrim)
        XCTAssertNotEqual(light.warningPanel, dark.warningPanel)
        XCTAssertNotEqual(light.warningLine, dark.warningLine)
        XCTAssertNotEqual(light.warningText, dark.warningText)
        XCTAssertNotEqual(light.skeleton, dark.skeleton)
        XCTAssertNotEqual(light.skeletonShine, dark.skeletonShine)
    }

    func testSemanticOverlayAndCategoryTokens() {
        let light = DsColorPalette.light
        let dark = DsColorPalette.dark

        XCTAssertEqual(light.onDanger, DsRGBA(hex: 0xFFFFFF))
        XCTAssertEqual(dark.onDanger, DsRGBA(hex: 0x111418))

        XCTAssertEqual(light.toastBg, DsRGBA(hex: 0xFFFFFF))
        XCTAssertEqual(light.toastText, DsRGBA(hex: 0x111418))
        XCTAssertEqual(light.toastSub, DsRGBA(hex: 0x5B616E))
        XCTAssertEqual(light.toastLine, DsRGBA(hex: 0xE3E6EB))
        XCTAssertEqual(dark.toastBg, DsRGBA(hex: 0x2C2F36))
        XCTAssertEqual(dark.toastText, DsRGBA(hex: 0xF3F4F6))
        XCTAssertEqual(dark.toastSub, DsRGBA(hex: 0xA9AFB9))
        XCTAssertEqual(dark.toastLine, DsRGBA(hex: 0x40444D))

        XCTAssertEqual(light.scrim.hex, 0x000000)
        XCTAssertEqual(light.scrim.alpha, Double(0x73) / 255.0, accuracy: 0.0001)
        XCTAssertEqual(dark.scrim.hex, 0x000000)
        XCTAssertEqual(dark.scrim.alpha, Double(0x8C) / 255.0, accuracy: 0.0001)

        XCTAssertEqual(light.shade.hex, 0x000000)
        XCTAssertEqual(light.shade.alpha, Double(0x4D) / 255.0, accuracy: 0.0001)
        XCTAssertEqual(dark.shade, light.shade)

        XCTAssertEqual(light.onMedia, DsRGBA(hex: 0xFFFFFF))
        XCTAssertEqual(light.onMediaSub.hex, 0xFFFFFF)
        XCTAssertEqual(light.onMediaSub.alpha, Double(0xBF) / 255.0, accuracy: 0.0001)

        XCTAssertEqual(light.warningLine, DsRGBA(hex: 0xF1E3B8))
        XCTAssertEqual(light.warningText, DsRGBA(hex: 0x5C4300))
        XCTAssertEqual(dark.warningLine, DsRGBA(hex: 0x3D3418))
        XCTAssertEqual(dark.warningText, DsRGBA(hex: 0xE8D9A8))

        XCTAssertEqual(light.skeleton, DsRGBA(hex: 0xEEF0F3))
        XCTAssertEqual(light.skeletonShine, DsRGBA(hex: 0xF8F9FA))
        XCTAssertEqual(dark.skeleton, DsRGBA(hex: 0x2A2D33))
        XCTAssertEqual(dark.skeletonShine, DsRGBA(hex: 0x363A42))

        let lightCategories = [
            light.category.exhibit,
            light.category.workshop,
            light.category.photo,
            light.category.meetup,
            light.category.lecture,
            light.category.party,
            light.category.outdoor,
            light.category.map,
        ]
        let darkCategories = [
            dark.category.exhibit,
            dark.category.workshop,
            dark.category.photo,
            dark.category.meetup,
            dark.category.lecture,
            dark.category.party,
            dark.category.outdoor,
            dark.category.map,
        ]
        XCTAssertEqual(lightCategories.count, 8)
        XCTAssertEqual(darkCategories.count, 8)
        for (l, d) in zip(lightCategories, darkCategories) {
            XCTAssertNotEqual(l, d)
        }
    }

    func testAppIconPlateLightAndDarkWCAGContrast() {
        XCTAssertEqual(DsColorPalette.light.appIconPlate, DsRGBA(hex: 0xFFFFFF))

        let darkPlate = DsColorPalette.dark.appIconPlate
        XCTAssertEqual(darkPlate, DsRGBA(hex: 0xF5F6F8))

        let charcoalWordmark = DsRGBA(hex: 0x2E3236)
        let navyWordmark = DsRGBA(hex: 0x1E3D7B)
        XCTAssertGreaterThanOrEqual(DsColorPalette.wcagContrast(charcoalWordmark, darkPlate), 7.0)
        XCTAssertGreaterThanOrEqual(DsColorPalette.wcagContrast(navyWordmark, darkPlate), 7.0)
    }

    // MARK: - Spacing & Radius

    func testSpaceAndRadiusTokens() {
        XCTAssertEqual(DsSpace.gutter, 16)
        XCTAssertEqual(DsSpace.md, 12)
        XCTAssertEqual(DsSpace.sm, 8)
        XCTAssertEqual(DsSpace.xs, 4)

        XCTAssertEqual(DsRadius.sm, 14)
        XCTAssertEqual(DsRadius.card, 18)
        XCTAssertEqual(DsRadius.field, 10)
        XCTAssertEqual(DsRadius.pill, 999)
    }

    // MARK: - Typography

    func testAll17PrimaryTypographyStylesAndTracking() {
        XCTAssertEqual(DsType.allPrimaryStyles.count, 17)

        let expected: [(name: String, style: DsTextStyle, size: CGFloat, lineHeight: CGFloat, weight: Font.Weight, tight: Bool)] = [
            ("displayL", DsType.displayL, 26, 34, .bold, false),
            ("display", DsType.display, 22, 30, .bold, true),
            ("titleL", DsType.titleL, 20, 28, .bold, false),
            ("title", DsType.title, 18, 26, .bold, true),
            ("headingL", DsType.headingL, 17, 24, .bold, false),
            ("price", DsType.price, 17, 24, .bold, false),
            ("heading", DsType.heading, 16, 24, .bold, true),
            ("subhead", DsType.subhead, 15, 22, .bold, false),
            ("body", DsType.body, 14, 22, .regular, true),
            ("bodyStrong", DsType.bodyStrong, 14, 22, .medium, true),
            ("bodyBold", DsType.bodyBold, 14, 22, .bold, false),
            ("label", DsType.label, 13, 18, .medium, true),
            ("labelRegular", DsType.labelRegular, 13, 18, .regular, true),
            ("labelBold", DsType.labelBold, 13, 18, .bold, false),
            ("caption", DsType.caption, 12, 16, .regular, true),
            ("captionStrong", DsType.captionStrong, 12, 16, .medium, true),
            ("captionBold", DsType.captionBold, 12, 16, .bold, false),
        ]

        XCTAssertEqual(DsType.allPrimaryStyles.map(\.name), expected.map(\.name))

        for (actual, exp) in zip(DsType.allPrimaryStyles, expected) {
            XCTAssertEqual(actual.style, exp.style, "Style mismatch for \(exp.name)")
            XCTAssertEqual(actual.style.fontSize, exp.size, "Font size mismatch for \(exp.name)")
            XCTAssertEqual(actual.style.lineHeight, exp.lineHeight, "Line height mismatch for \(exp.name)")
            XCTAssertEqual(actual.style.weight, exp.weight, "Weight mismatch for \(exp.name)")
            XCTAssertEqual(actual.style.tight, exp.tight, "Tight flag mismatch for \(exp.name)")

            let expectedTracking = exp.tight ? -0.01 * exp.size : 0
            XCTAssertEqual(actual.style.tracking, expectedTracking, accuracy: 0.0001, "Tracking mismatch for \(exp.name)")
        }

        XCTAssertEqual(DsType.bodyMedium, DsType.bodyStrong)
        XCTAssertEqual(DsType.captionMedium, DsType.captionStrong)
    }

    // MARK: - Icons

    func testAllDsIconsHaveValidSFSymbols() {
        XCTAssertFalse(DsIconName.allCases.isEmpty)
        for icon in DsIconName.allCases {
            XCTAssertFalse(icon.systemName.isEmpty, "Empty systemName for \(icon)")
            XCTAssertNotNil(
                UIImage(systemName: icon.systemName),
                "SF Symbol '\(icon.systemName)' for \(icon) could not be loaded"
            )
        }
    }

    // MARK: - Toast State

    @MainActor
    func testToastStateDefaultsAndResetsToneAndTracksSerial() {
        let state = DsToastState()
        XCTAssertNil(state.message)
        XCTAssertEqual(state.tone, .success)
        XCTAssertEqual(state.serial, 0)

        state.show("저장했어요")
        XCTAssertEqual(state.message, "저장했어요")
        XCTAssertEqual(state.tone, .success)
        XCTAssertEqual(state.serial, 1)

        state.show("실패했어요", tone: .error)
        XCTAssertEqual(state.message, "실패했어요")
        XCTAssertEqual(state.tone, .error)
        XCTAssertEqual(state.serial, 2)

        state.show("됐어요")
        XCTAssertEqual(state.message, "됐어요")
        XCTAssertEqual(state.tone, .success)
        XCTAssertEqual(state.serial, 3)

        state.clear()
        XCTAssertNil(state.message)
        XCTAssertEqual(state.serial, 3)
    }

    // MARK: - Won Formatter

    func testWonFormatter() {
        XCTAssertEqual(DsWonFormatter.format("85000"), "85,000원")
        XCTAssertEqual(DsWonFormatter.format(""), "")
        XCTAssertEqual(DsWonFormatter.format("0"), "0원")
        XCTAssertEqual(DsWonFormatter.format("0001000"), "1,000원")
        XCTAssertEqual(DsWonFormatter.format("1234567"), "1,234,567원")
    }

    // MARK: - Legal Config, Legal Document & Permission Guide

    func testLegalConfigParseHTTPSURL() {
        XCTAssertEqual(
            LegalConfig.parseHTTPSURL("https://example.com/privacy")?.absoluteString,
            "https://example.com/privacy"
        )
        XCTAssertEqual(
            LegalConfig.parseHTTPSURL("  HTTPS://example.com/terms?v=1#sec  ")?.absoluteString,
            "HTTPS://example.com/terms?v=1#sec"
        )

        let invalidInputs: [String?] = [
            nil,
            "",
            "   ",
            "http://example.com/privacy",
            "ftp://example.com/privacy",
            "javascript:alert(1)",
            "https://example.com/with space",
            "https://example.com/\"quoted\"",
            "https://example.com/back\\slash",
            "https://example.com/\nnewline",
            "https://example.com/\u{0000}ctrl",
            "https://",
            "https:///missing-host",
            "https://user@example.com/path",
            "https://user:pass@example.com/path",
            "https://@example.com/path",
        ]
        for input in invalidInputs {
            XCTAssertNil(LegalConfig.parseHTTPSURL(input), "Expected nil for: \(String(describing: input))")
        }
    }

    func testLegalConfigParseSupportEmailAndRoutes() {
        XCTAssertEqual(LegalConfig.parseSupportEmail("support@dasisiheung.com"), "support@dasisiheung.com")
        XCTAssertEqual(LegalConfig.parseSupportEmail("  help@example.co.kr "), "help@example.co.kr")

        for invalid in [nil, "", "   ", "not-an-email", "a@localhost", "a b@example.com", "\"a\"@example.com", "a\\b@example.com"] {
            XCTAssertNil(LegalConfig.parseSupportEmail(invalid))
        }

        XCTAssertNil(LegalConfig.url(for: "unknown"))
    }

    func testLegalDocumentsAdaptedForIOSWithoutAndroidOrPushTerms() {
        XCTAssertEqual(LegalDocument.allCases, [.terms, .privacy, .location])
        XCTAssertEqual(LegalDocument.terms.title, "이용약관")
        XCTAssertEqual(LegalDocument.privacy.title, "개인정보 처리방침")
        XCTAssertEqual(LegalDocument.location.title, "위치기반서비스 이용약관")

        XCTAssertEqual(LegalDocument.terms.sections.count, 5)
        XCTAssertEqual(LegalDocument.privacy.sections.count, 5)
        XCTAssertEqual(LegalDocument.location.sections.count, 3)

        let forbiddenTerms = [
            "FCM",
            "Firebase",
            "Kakao",
            "Android",
            "AD_ID",
            "READ_MEDIA_IMAGES",
            "ACCESS_FINE_LOCATION",
            "ACCESS_COARSE_LOCATION",
            "푸시 토큰",
            "Keystore",
        ]

        for document in [LegalDocument.privacy, LegalDocument.location] {
            let fullText = ([document.title] + document.sections.flatMap { [$0.title, $0.body] }).joined(separator: "\n")
            for forbidden in forbiddenTerms {
                XCTAssertFalse(
                    fullText.localizedCaseInsensitiveContains(forbidden),
                    "\(document.rawValue) must not contain '\(forbidden)'"
                )
            }
        }

        let privacyText = LegalDocument.privacy.sections.map(\.body).joined(separator: "\n")
        XCTAssertTrue(privacyText.contains("Apple MapKit"))
        XCTAssertTrue(privacyText.contains("IDFA"))
        XCTAssertTrue(privacyText.contains("Keychain"))

        let locationText = LegalDocument.location.sections.map(\.body).joined(separator: "\n")
        XCTAssertTrue(locationText.contains("앱을 사용하는 동안 위치 접근 권한"))
        XCTAssertTrue(locationText.contains("iOS 기기 설정"))
    }

    func testPermissionGuideContentExcludesPushNotifications() {
        XCTAssertEqual(PermissionGuideContent.screenTitle, "권한 설정 안내")
        XCTAssertEqual(PermissionGuideContent.heading, "앱에서 사용하는 접근 권한")
        XCTAssertEqual(PermissionGuideContent.items.count, 2)
        XCTAssertEqual(PermissionGuideContent.items.map(\.title), [
            "위치 (선택)",
            "사진·파일 (전체 보관함 권한 없음)",
        ])

        let allText = ([PermissionGuideContent.heading, PermissionGuideContent.subtitle] +
            PermissionGuideContent.items.flatMap { [$0.title, $0.description] }).joined(separator: "\n")
        XCTAssertFalse(allText.contains("알림"))
        XCTAssertFalse(allText.contains("푸시"))
        XCTAssertFalse(allText.localizedCaseInsensitiveContains("Android"))
    }

    // MARK: - Dynamic Type & WCAG Accent

    func testTypographyScalesWithDynamicTypeCategory() {
        for (name, style) in DsType.allPrimaryStyles {
            let small = style.scaledFontSize(for: .extraSmall)
            let standard = style.scaledFontSize(for: .large)
            let ax = style.scaledFontSize(for: .accessibilityExtraLarge)

            XCTAssertLessThan(small, standard, "Expected extraSmall < large for \(name)")
            XCTAssertLessThan(standard, ax, "Expected large < accessibilityExtraLarge for \(name)")

            let smallLH = style.scaledLineHeight(for: .extraSmall)
            let standardLH = style.scaledLineHeight(for: .large)
            let axLH = style.scaledLineHeight(for: .accessibilityExtraLarge)
            XCTAssertLessThan(smallLH, standardLH, "Expected lineHeight extraSmall < large for \(name)")
            XCTAssertLessThan(standardLH, axLH, "Expected lineHeight large < accessibilityExtraLarge for \(name)")
        }
    }

    func testPointTextPassesWCAGContrastAgainstBackgrounds() {
        XCTAssertGreaterThanOrEqual(
            DsColorPalette.wcagContrast(DsColorPalette.light.pointText, DsColorPalette.light.bg),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            DsColorPalette.wcagContrast(DsColorPalette.light.pointText, DsColorPalette.light.surface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            DsColorPalette.wcagContrast(DsColorPalette.dark.pointText, DsColorPalette.dark.bg),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            DsColorPalette.wcagContrast(DsColorPalette.light.onPoint, DsColorPalette.light.point),
            7.0
        )
    }

    @MainActor
    func testProviderModelTabStacksRouteIndependently() async {
        let owner = SessionSnapshot(generation: 1, identity: SessionIdentity(memberID: 1, role: .provider), end: nil)
        let model = ProviderModel(api: ExploreAPI(client: .shared, owner: owner), memberID: 1)

        model.activeTab = .mySpace
        model.push(.spaceInfo(10))
        XCTAssertEqual(model.mySpaceStack, [.spaceInfo(10)])
        XCTAssertTrue(model.requestsStack.isEmpty)
        XCTAssertTrue(model.hasActiveRoute)

        model.activeTab = .requests
        model.push(.review(20))
        XCTAssertEqual(model.requestsStack, [.review(20)])
        XCTAssertEqual(model.mySpaceStack, [.spaceInfo(10)])

        model.back()
        XCTAssertTrue(model.requestsStack.isEmpty)
        XCTAssertEqual(model.mySpaceStack, [.spaceInfo(10)])

        model.activeTab = .mySpace
        model.back()
        XCTAssertFalse(model.hasActiveRoute)
    }

    @MainActor
    func testChatBubbleKeepsMetadataAdjacentToShortBubblesAndCapsLongWidth() throws {
        func nonBackgroundXRange(for bubble: DsChatBubble, width: CGFloat = 360) throws -> (minX: Int, maxX: Int, height: CGFloat) {
            let renderer = ImageRenderer(
                content: bubble
                    .frame(width: width)
                    .background(Color.black)
                    .environment(\.colorScheme, .dark)
            )
            renderer.scale = 1
            let cgImage = try XCTUnwrap(renderer.cgImage)
            let bytesPerPixel = 4
            let widthPx = cgImage.width
            let heightPx = cgImage.height
            let bytesPerRow = widthPx * bytesPerPixel
            var data = [UInt8](repeating: 0, count: bytesPerRow * heightPx)
            let context = try XCTUnwrap(CGContext(
                data: &data,
                width: widthPx,
                height: heightPx,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: widthPx, height: heightPx))

            var minX = widthPx
            var maxX = -1
            for y in 0..<heightPx {
                for x in 0..<widthPx {
                    let offset = y * bytesPerRow + x * bytesPerPixel
                    if data[offset] > 5 || data[offset + 1] > 5 || data[offset + 2] > 5 {
                        minX = min(minX, x)
                        maxX = max(maxX, x)
                    }
                }
            }
            return (minX, maxX, CGFloat(heightPx))
        }

        let shortMine = try nonBackgroundXRange(
            for: DsChatBubble(mine: true, text: "아 네.", time: "22:50", read: true)
        )
        XCTAssertGreaterThan(shortMine.minX, 200, "Short sent bubble + metadata should stay near trailing edge, got minX=\(shortMine.minX)")

        let shortOther = try nonBackgroundXRange(
            for: DsChatBubble(mine: false, text: "ㅎㅎ", time: "22:47")
        )
        XCTAssertLessThan(shortOther.maxX, 160, "Short received bubble + metadata should stay near leading edge, got maxX=\(shortOther.maxX)")

        let longOther = try nonBackgroundXRange(
            for: DsChatBubble(mine: false, text: String(repeating: "가나다라마바사 ", count: 12), time: "22:47")
        )
        XCTAssertGreaterThan(longOther.height, 60, "Long message should wrap across multiple lines")
        XCTAssertLessThanOrEqual(longOther.maxX, 328, "Long message should preserve at least 32pt spacer on trailing edge")
    }

    func testPrivacyManifestDeclaresUserDefaultsReasonAndNoTracking() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        let apis = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let userDefaultsEntry = try XCTUnwrap(
            apis.first { ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults" }
        )
        let reasons = try XCTUnwrap(userDefaultsEntry["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertTrue(reasons.contains("CA92.1"))
    }

    func testInfoPlistDeclaresExemptEncryptionAndLocationDescription() throws {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool, false)
        let locationUsage = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") as? String
        )
        XCTAssertFalse(locationUsage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
