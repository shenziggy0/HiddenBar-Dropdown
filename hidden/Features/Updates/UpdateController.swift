//
//  UpdateController.swift
//  Hidden Bar
//
//  Sparkle auto-update for the direct (GitHub / Homebrew) build only. The
//  "Hidden Bar Direct" target compiles this file and defines HIDDENBAR_SPARKLE;
//  the App Store target does neither, so Sparkle never reaches that binary.
//

#if HIDDENBAR_SPARKLE
import AppKit
import Sparkle

final class UpdateController: NSObject, SPUStandardUserDriverDelegate {
    static let shared = UpdateController()

    private var standardController: SPUStandardUpdaterController?

    /// This fork does not ship an update feed, so Sparkle never contacts the
    /// upstream appcast or replaces the app.
    static var hasUpdateFeed: Bool {
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        return feed?.isEmpty == false
    }

    override init() {
        super.init()
        guard Self.hasUpdateFeed else { return }
        // A test host never starts the updater: no scheduled check, no feed fetch.
        standardController = SPUStandardUpdaterController(startingUpdater: AppDefaults.allowsHostSideEffects,
                                                          updaterDelegate: nil,
                                                          userDriverDelegate: self)
    }

    /// Persisted by Sparkle itself (SUEnableAutomaticChecks in user defaults).
    var automaticallyChecksForUpdates: Bool {
        get {
            if AppDefaults.allowsHostSideEffects, let standardController {
                return standardController.updater.automaticallyChecksForUpdates
            }
            return AppDefaults.store.bool(forKey: Self.checksKey)
        }
        set {
            // Sparkle stores this in the app's real preferences domain; a test
            // host keeps the same key in the test suite instead.
            if AppDefaults.allowsHostSideEffects, let standardController {
                standardController.updater.automaticallyChecksForUpdates = newValue
            } else {
                AppDefaults.store.set(newValue, forKey: Self.checksKey)
            }
        }
    }

    private static let checksKey = "SUEnableAutomaticChecks"

    var lastUpdateCheckDate: Date? {
        guard AppDefaults.allowsHostSideEffects, let standardController else { return nil }
        return standardController.updater.lastUpdateCheckDate
    }

    /// The About pane's button: the same user-initiated check as the menu item.
    func checkForUpdates() {
        guard AppDefaults.allowsHostSideEffects, let standardController else { return }
        standardController.checkForUpdates(nil)
    }

    func makeMenuItem() -> NSMenuItem? {
        guard let standardController else { return nil }
        let item = NSMenuItem(title: "Check for Updates...".localized,
                              action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
                              keyEquivalent: "")
        item.target = standardController
        return item
    }

    // MARK: SPUStandardUserDriverDelegate

    // The app is LSUIElement (no Dock icon, never frontmost), so a scheduled
    // update alert would open behind other windows. Opt in to gentle reminders
    // and bring the alert forward ourselves.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                   forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        guard handleShowingUpdate else { return }
        NSApp.activate(ignoringOtherApps: true)
    }
}
#endif
