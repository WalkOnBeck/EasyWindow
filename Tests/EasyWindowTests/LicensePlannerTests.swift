import XCTest
@testable import EasyWindow

final class LicensePlannerTests: XCTestCase {
    func testActivationOverridesTrial() {
        XCTAssertEqual(LicensePlanner.status(hasActivation: true, trialDaysRemaining: 9), .active)
        XCTAssertEqual(LicensePlanner.status(hasActivation: false, trialDaysRemaining: 9), .trial(daysRemaining: 9))
        XCTAssertEqual(LicensePlanner.status(hasActivation: false, trialDaysRemaining: 0), .needsActivation)
    }

    func testTrialDaysClampToZero() {
        let installed = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(LicensePlanner.trialDaysRemaining(now: installed, installedAt: installed), 14)
        let afterThreeDays = installed.addingTimeInterval(3 * 86_400)
        XCTAssertEqual(LicensePlanner.trialDaysRemaining(now: afterThreeDays, installedAt: installed), 11)
        let longAfter = installed.addingTimeInterval(60 * 86_400)
        XCTAssertEqual(LicensePlanner.trialDaysRemaining(now: longAfter, installedAt: installed), 0)
    }

    func testStatusLabels() {
        XCTAssertEqual(LicensePlanner.label(for: .active), "已激活")
        XCTAssertEqual(LicensePlanner.label(for: .trial(daysRemaining: 5)), "试用中 · 剩余 5 天")
        XCTAssertEqual(LicensePlanner.label(for: .needsActivation), "需要激活")
        XCTAssertEqual(LicensePlanner.label(for: .unavailable), "不可用")
    }

    func testWindowManagementAllowedExceptUnavailable() {
        XCTAssertTrue(LicensePlanner.isWindowManagementAllowed(.active))
        XCTAssertTrue(LicensePlanner.isWindowManagementAllowed(.trial(daysRemaining: 1)))
        XCTAssertTrue(LicensePlanner.isWindowManagementAllowed(.needsActivation))
        XCTAssertFalse(LicensePlanner.isWindowManagementAllowed(.unavailable))
    }

    @MainActor
    func testInMemoryKeyStoreRoundTrip() {
        let store = InMemoryLicenseKeyStore()
        XCTAssertNil(store.storedKeyReference)
        store.saveKeyReference("keychain-ref")
        XCTAssertEqual(store.storedKeyReference, "keychain-ref")
        store.clearKeyReference()
        XCTAssertNil(store.storedKeyReference)
    }
}
