//
//  AccessibilityPermissionTests.swift
//  HiddenBarTests
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import AppKit
import XCTest

private final class FakeTrust: AccessibilityTrustProviding {
    var isTrusted: Bool
    init(_ isTrusted: Bool) { self.isTrusted = isTrusted }
}

final class AccessibilityPermissionTests: XCTestCase {
    private func make(needsPermission: Bool = true, trusted: Bool, notifications: NotificationCenter = NotificationCenter())
        -> (AccessibilityPermission, FakeTrust, counts: () -> (changes: Int, restores: Int)) {
        let trust = FakeTrust(trusted)
        let permission = AccessibilityPermission(needsPermission: needsPermission, trust: trust,
                                                 notifications: notifications, recheckDelay: 0)
        var changes = 0, restores = 0
        permission.onChange = { changes += 1 }
        permission.onRestored = { restores += 1 }
        return (permission, trust, { (changes, restores) })
    }

    // Given the native engine without the grant
    // Then the permission is missing and a click on the expanded arrow opens Preferences
    func testMissingPermissionOpensPreferencesFromTheExpandedArrow() {
        let (permission, _, _) = make(trusted: false)
        XCTAssertTrue(permission.isMissing)
        XCTAssertTrue(permission.arrowClickOpensPreferences(isCollapsed: false))
        XCTAssertFalse(permission.arrowClickOpensPreferences(isCollapsed: true), "expanding needs no permission")
    }

    // Given the grant, or an engine that needs none (legacy, App Store)
    // Then nothing is missing and the arrow keeps its usual action
    func testGrantedOrUnneededPermissionLeavesTheArrowAlone() {
        for (needs, trusted) in [(true, true), (false, false), (false, true)] {
            let (permission, _, _) = make(needsPermission: needs, trusted: trusted)
            XCTAssertFalse(permission.isMissing, "needs=\(needs) trusted=\(trusted)")
            XCTAssertFalse(permission.arrowClickOpensPreferences(isCollapsed: false), "needs=\(needs) trusted=\(trusted)")
        }
    }

    // Given the grant was missing
    // When this app's own grant arrives
    // Then the collapse is retried once, and repeat notifications leave it alone
    func testRestoredPermissionRetriesOnce() {
        let (permission, trust, counts) = make(trusted: false)
        permission.recheck()
        XCTAssertEqual(counts().restores, 0, "still missing")
        trust.isTrusted = true
        permission.recheck()
        permission.recheck()
        XCTAssertEqual(counts().restores, 1)
        XCTAssertEqual(counts().changes, 3, "Preferences refreshes on every notification")
        XCTAssertFalse(permission.isMissing)
    }

    // Given the grant is in place
    // When another app's grant changes (same system notification)
    // Then nothing is retried, so a bar the user expanded stays expanded
    func testOtherAppsGrantChangesDoNotRetry() {
        let (permission, _, counts) = make(trusted: true)
        for _ in 0..<3 { permission.recheck() }
        XCTAssertEqual(counts().restores, 0)
    }

    func testRevokedThenRestoredRetriesAgain() {
        let (permission, trust, counts) = make(trusted: true)
        trust.isTrusted = false
        permission.recheck()
        XCTAssertTrue(permission.isMissing)
        XCTAssertEqual(counts().restores, 0)
        trust.isTrusted = true
        permission.recheck()
        XCTAssertEqual(counts().restores, 1)
    }

    // The legacy engine never watches for the grant, so it can never retry.
    func testUnneededPermissionNeverRetries() {
        let (permission, trust, counts) = make(needsPermission: false, trusted: false)
        trust.isTrusted = true
        permission.recheck()
        XCTAssertEqual(counts().restores, 0)
    }

    // Given the grant was missing
    // When macOS posts its Accessibility notification after the user flips the switch
    // Then the trust is re-read and the collapse retried without a relaunch
    func testSystemNotificationTriggersTheRetry() {
        let center = NotificationCenter()
        let (permission, trust, _) = make(trusted: false, notifications: center)
        let restored = expectation(description: "restored")
        permission.onRestored = { restored.fulfill() }
        trust.isTrusted = true
        center.post(name: AccessibilityPermission.systemChangeNotification, object: nil)
        wait(for: [restored], timeout: 2)
    }

    func testUnneededPermissionDoesNotObserve() {
        let center = NotificationCenter()
        let (permission, trust, counts) = make(needsPermission: false, trusted: false, notifications: center)
        trust.isTrusted = true
        center.post(name: AccessibilityPermission.systemChangeNotification, object: nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(counts().changes, 0)
        _ = permission
    }
}

/// Pure identity comparison. No signing APIs and no tccutil.
final class CodeSigningIdentityTests: XCTestCase {
    private let base = CodeSigningIdentity(
        bundleID: "com.shenziggy0.hiddenbar-dropdown",
        cdhash: "aabbccdd",
        teamID: "TEAM123",
        signingIdentifier: "com.shenziggy0.hiddenbar-dropdown")

    func test_recordedValueRoundTrips() {
        XCTAssertEqual(CodeSigningIdentity.parse(base.recordedValue), base)
        XCTAssertNil(CodeSigningIdentity.parse("1.0/1/42/0"))
        XCTAssertNil(CodeSigningIdentity.parse(""))
    }

    func test_missingPreviousRecordRequiresReset() {
        XCTAssertTrue(base.requiresReset(comparedTo: nil))
    }

    func test_sameIdentityDoesNotRequireReset() {
        XCTAssertFalse(base.requiresReset(comparedTo: base))
        var sameHashDifferentCase = base
        sameHashDifferentCase.cdhash = "AABBCCDD"
        XCTAssertFalse(sameHashDifferentCase.requiresReset(comparedTo: base))
    }

    func test_bundleIDChangeRequiresReset() {
        var changed = base
        changed.bundleID = "com.example.other"
        XCTAssertTrue(changed.requiresReset(comparedTo: base))
    }

    func test_cdhashChangeRequiresReset() {
        var changed = base
        changed.cdhash = "11223344"
        XCTAssertTrue(changed.requiresReset(comparedTo: base))
    }

    func test_teamIDChangeRequiresReset() {
        var changed = base
        changed.teamID = "OTHERTEAM"
        XCTAssertTrue(changed.requiresReset(comparedTo: base))
        var emptied = base
        emptied.teamID = ""
        XCTAssertTrue(emptied.requiresReset(comparedTo: base))
    }

    func test_signingIdentifierChangeRequiresReset() {
        var changed = base
        changed.signingIdentifier = "com.example.other"
        XCTAssertTrue(changed.requiresReset(comparedTo: base))
    }
}

/// Only exercise the launch decision. No test runs tccutil.
final class InstallationPermissionResetTests: XCTestCase {
    private let suite = "test.dropdown.install." + UUID().uuidString
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private let id = "com.shenziggy0.hiddenbar-dropdown"
    private let identity = CodeSigningIdentity(
        bundleID: "com.shenziggy0.hiddenbar-dropdown",
        cdhash: "aabbccdd",
        teamID: "",
        signingIdentifier: "com.shenziggy0.hiddenbar-dropdown")

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func launch(bundle: String = "com.shenziggy0.hiddenbar-dropdown",
                        identity: CodeSigningIdentity? = nil,
                        installed: Bool = true, testing: Bool = false) -> [[String]] {
        InstallationPermissionReset.commandsForLaunch(
            bundleID: bundle, identity: identity ?? self.identity,
            installed: installed, underXCTest: testing, defaults: defaults)
    }

    func test_onlyResetsTwoServicesOnceAndKeepsSettings() {
        defaults.set(["example.app"], forKey: "savedIcons")
        XCTAssertEqual(launch(), [["reset", "Accessibility", id], ["reset", "ScreenCapture", id]])
        XCTAssertEqual(launch(), [])
        XCTAssertEqual(defaults.string(forKey: InstallationPermissionReset.key), identity.recordedValue)
        XCTAssertEqual(defaults.stringArray(forKey: "savedIcons"), ["example.app"])
    }

    func test_sameSignatureReplacementDoesNotReset() {
        XCTAssertEqual(launch().count, 2)
        XCTAssertTrue(launch().isEmpty)
        XCTAssertTrue(launch().isEmpty)
    }

    func test_cdhashChangeResetsOnce() {
        XCTAssertEqual(launch().count, 2)
        var next = identity
        next.cdhash = "11223344"
        XCTAssertEqual(launch(identity: next).count, 2)
        XCTAssertTrue(launch(identity: next).isEmpty)
    }

    func test_teamAndSigningIdentifierChangesReset() {
        XCTAssertEqual(launch().count, 2)
        var teamChanged = identity
        teamChanged.teamID = "TEAM123"
        XCTAssertEqual(launch(identity: teamChanged).count, 2)
        XCTAssertTrue(launch(identity: teamChanged).isEmpty)

        var identifierChanged = teamChanged
        identifierChanged.signingIdentifier = "com.example.renamed"
        XCTAssertEqual(launch(identity: identifierChanged).count, 2)
        XCTAssertTrue(launch(identity: identifierChanged).isEmpty)
    }

    func test_legacyInstallationRecordResetsOnceThenTracksSignature() {
        defaults.set("1.0/1/42/0", forKey: InstallationPermissionReset.key)
        XCTAssertEqual(launch().count, 2)
        XCTAssertEqual(defaults.string(forKey: InstallationPermissionReset.key), identity.recordedValue)
        XCTAssertTrue(launch().isEmpty)
    }

    func test_unreadableSignatureDoesNotReset() {
        XCTAssertTrue(InstallationPermissionReset.commandsForLaunch(
            bundleID: id, identity: nil, installed: true, underXCTest: false, defaults: defaults).isEmpty)
        XCTAssertNil(defaults.string(forKey: InstallationPermissionReset.key))
        XCTAssertEqual(launch().count, 2)
    }

    func test_otherBundlesUninstalledCopiesAndTestHostsNeverReset() {
        XCTAssertTrue(launch(bundle: "com.dwarvesv.minimalbar").isEmpty)
        XCTAssertTrue(launch(bundle: "").isEmpty)
        XCTAssertTrue(launch(installed: false).isEmpty)
        XCTAssertTrue(launch(testing: true).isEmpty)
        var mismatched = identity
        mismatched.bundleID = "com.dwarvesv.minimalbar"
        XCTAssertTrue(launch(identity: mismatched).isEmpty)
        XCTAssertEqual(launch().count, 2)
    }
}
