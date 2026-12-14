//
//  AppDefaults.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import Foundation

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

/// Finder can replace an app with another copy of the same build. The file
/// number changes on replacement but survives relaunches and a rename.
enum InstallationPermissionReset {
    private static let dropdownID = "com.shenziggy0.hiddenbar-dropdown"
    private static let key = "dropdownPermissionResetInstallation"

    static func commandsForLaunch(bundleID: String?, version: String, build: String,
                                  executable: URL?, installed: Bool, underXCTest: Bool,
                                  defaults: UserDefaults) -> [[String]] {
        guard installed, !underXCTest, bundleID == dropdownID, let executable,
              let attributes = try? FileManager.default.attributesOfItem(atPath: executable.path),
              let number = attributes[.systemFileNumber] as? NSNumber,
              let modified = attributes[.modificationDate] as? Date else { return [] }
        let installation = "\(version)/\(build)/\(number)/\(modified.timeIntervalSinceReferenceDate.bitPattern)"
        guard defaults.string(forKey: key) != installation else { return [] }

        // Record the attempt before revocation. Even if macOS requires a
        // relaunch, never clear a permission the user just granted on restart.
        defaults.set(installation, forKey: key)
        return [["reset", "Accessibility", dropdownID], ["reset", "ScreenCapture", dropdownID]]
    }

    #if HIDDENBAR_NATIVE_VISIBILITY && !DEBUG
    static func prepareForLaunch(completion: @escaping () -> Void) {
        let app = Bundle.main
        let folders = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        let commands = commandsForLaunch(
            bundleID: app.bundleIdentifier,
            version: app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            build: app.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
            executable: app.executableURL,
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
