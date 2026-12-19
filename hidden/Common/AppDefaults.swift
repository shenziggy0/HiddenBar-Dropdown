//
//  AppDefaults.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import Foundation
#if canImport(Security)
import Security
#endif

/// The one place the app reads its preferences store and decides whether this
/// process may touch the real install.
///
/// A test host launches with the shipping bundle id, so `UserDefaults.standard`
/// there is the user's real `com.dwarvesv.minimalbar` domain. Under XCTest the
/// store is a dedicated suite, wiped the first time it is read, and side effects
/// that act on the real machine (moving or trashing the app, login items,
/// Sparkle, quitting for a second copy) are skipped. A shipping launch keeps
/// `UserDefaults.standard` and every side effect.
enum AppDefaults {
    static let testSuiteName = "com.dwarvesv.minimalbar.tests"

    /// Set to `1` in a test run's environment to let the launch side effects run.
    static let sideEffectsOptInVariable = "HIDDEN_BAR_TEST_HOST_SIDE_EFFECTS"

    /// A test sets this to run a side effect on purpose, for itself only.
    static var sideEffectsOptIn = false

    /// The preferences store every setting, notice and ledger reads and writes.
    static let store: UserDefaults = makeStore(underXCTest: isRunningUnderXCTest)

    static var isRunningUnderXCTest: Bool {
        NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// False in a test host unless a test or the environment opted in.
    static var allowsHostSideEffects: Bool {
        allowsHostSideEffects(underXCTest: isRunningUnderXCTest, optedIn: sideEffectsOptIn,
                              environment: ProcessInfo.processInfo.environment)
    }

    static func allowsHostSideEffects(underXCTest: Bool, optedIn: Bool, environment: [String: String]) -> Bool {
        !underXCTest || optedIn || environment[sideEffectsOptInVariable] == "1"
    }

    static func makeStore(underXCTest: Bool) -> UserDefaults {
        guard underXCTest, let suite = UserDefaults(suiteName: testSuiteName) else { return .standard }
        suite.removePersistentDomain(forName: testSuiteName)
        return suite
    }

    /// The domain this process keeps its own preferences in: the bundle domain
    /// on a shipping launch, the test suite under XCTest. Readers that must not
    /// see the global domain (where macOS keeps the system language) name this.
    static var storeDomain: String? {
        isRunningUnderXCTest ? testSuiteName : Bundle.main.bundleIdentifier
    }
}

/// Bundle ID plus the code-signing fields TCC uses to keep a grant. A copy of
/// the same signed build keeps these values; a new signature or identifier
/// does not.
struct CodeSigningIdentity: Equatable {
    var bundleID: String
    var cdhash: String
    var teamID: String
    var signingIdentifier: String

    /// Stable preference value. Fields are joined with a unit separator so a
    /// later parse can recover each part.
    var recordedValue: String {
        [bundleID, cdhash.lowercased(), teamID, signingIdentifier].joined(separator: "\u{1e}")
    }

    static func parse(_ recorded: String) -> CodeSigningIdentity? {
        let parts = recorded.split(separator: "\u{1e}", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return CodeSigningIdentity(bundleID: parts[0], cdhash: parts[1], teamID: parts[2], signingIdentifier: parts[3])
    }

    /// Reset when there is no previous record, or when Bundle ID, CDHash, team
    /// or signing identifier differs. Version, build, inode and timestamps are
    /// ignored.
    func requiresReset(comparedTo previous: CodeSigningIdentity?) -> Bool {
        guard let previous else { return true }
        return bundleID != previous.bundleID
            || cdhash.lowercased() != previous.cdhash.lowercased()
            || teamID != previous.teamID
            || signingIdentifier != previous.signingIdentifier
    }
}

/// Reset Accessibility and Screen Recording only when this Direct install's
/// Bundle ID or code signature changed. Replacing the app with another copy of
/// the same signed build keeps the existing grants.
enum InstallationPermissionReset {
    static let dropdownID = "com.shenziggy0.hiddenbar-dropdown"
    static let key = "dropdownPermissionResetInstallation"

    static func commandsForLaunch(bundleID: String?, identity: CodeSigningIdentity?,
                                  installed: Bool, underXCTest: Bool,
                                  defaults: UserDefaults) -> [[String]] {
        guard installed, !underXCTest, bundleID == dropdownID,
              let identity, identity.bundleID == bundleID else { return [] }
        let previous = defaults.string(forKey: key).flatMap(CodeSigningIdentity.parse)
        guard identity.requiresReset(comparedTo: previous) else { return [] }

        // Record the attempt before revocation. Even if macOS requires a
        // relaunch, never clear a permission the user just granted on restart.
        defaults.set(identity.recordedValue, forKey: key)
        return [["reset", "Accessibility", dropdownID], ["reset", "ScreenCapture", dropdownID]]
    }

    /// Reads CDHash, team and signing identifier from a signed bundle or
    /// executable. Returns nil when the signature cannot be read.
    static func signingIdentity(bundleID: String, codeURL: URL) -> CodeSigningIdentity? {
        #if canImport(Security)
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(codeURL as CFURL, SecCSFlags(), &staticCode) == errSecSuccess,
              let staticCode else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: SecCSFlags.RawValue(kSecCSSigningInformation))
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let hash = dict[kSecCodeInfoUnique as String] as? Data, !hash.isEmpty else { return nil }
        let cdhash = hash.map { String(format: "%02x", $0) }.joined()
        let teamID = dict[kSecCodeInfoTeamIdentifier as String] as? String ?? ""
        let signingIdentifier = dict[kSecCodeInfoIdentifier as String] as? String ?? ""
        return CodeSigningIdentity(bundleID: bundleID, cdhash: cdhash, teamID: teamID,
                                   signingIdentifier: signingIdentifier)
        #else
        _ = bundleID
        _ = codeURL
        return nil
        #endif
    }

    #if HIDDENBAR_NATIVE_VISIBILITY && !DEBUG
    static func prepareForLaunch(completion: @escaping () -> Void) {
        let app = Bundle.main
        let folders = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        let bundleID = app.bundleIdentifier
        let identity = bundleID.flatMap { id in
            signingIdentity(bundleID: id, codeURL: app.bundleURL)
                ?? app.executableURL.flatMap { signingIdentity(bundleID: id, codeURL: $0) }
        }
        let commands = commandsForLaunch(
            bundleID: bundleID,
            identity: identity,
            installed: NativeVisibilityEngine.isInApplicationsFolder(app.bundleURL, applicationFolders: folders),
            underXCTest: AppDefaults.isRunningUnderXCTest, defaults: AppDefaults.store)
        guard !commands.isEmpty else { return completion() }

        DispatchQueue.global(qos: .userInitiated).async {
            for arguments in commands {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                task.arguments = arguments
                let finished = DispatchSemaphore(value: 0)
                task.terminationHandler = { _ in finished.signal() }
                do {
                    try task.run()
                    if finished.wait(timeout: .now() + 5) == .timedOut {
                        if task.isRunning { task.terminate() }
                        NSLog("Permission reset timed out for \(arguments[1])")
                    } else if task.terminationStatus != 0 {
                        NSLog("Permission reset failed for \(arguments[1]), exit \(task.terminationStatus)")
                    }
                } catch {
                    NSLog("Could not reset \(arguments[1]): \(error.localizedDescription)")
                }
            }
            DispatchQueue.main.async { completion() }
        }
    }
    #endif
}
