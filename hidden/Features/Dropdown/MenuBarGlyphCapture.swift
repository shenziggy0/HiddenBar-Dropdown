//
//  MenuBarGlyphCapture.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import AppKit
import ApplicationServices
import CoreGraphics

/// Screen Recording is optional. Without it the dropdown shows each app's icon.
/// With it, the strip can show the menu-bar picture itself. Nothing is saved or sent.
enum ScreenRecordingPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Adds this app to the Screen Recording list and opens the pane so the switch can be flipped.
    static func request() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Copies menu-bar status-item windows. Listing (owner and bounds) needs no
/// Screen Recording. The pixels do, and stay in memory for the strip only.
enum MenuBarGlyphCapture {
    private static let lock = NSLock()
    private static var cache: [String: NSImage] = [:]
    private static var lastKnownOriginX: [String: CGFloat] = [:]
    private static var appearanceObserver: NSObjectProtocol?
    /// kCGStatusWindowLevel. Status items live on this layer.
    private static let statusLayer = 25

    private static func installAppearanceObserverIfNeeded() {
        lock.lock()
        let installed = appearanceObserver != nil
        lock.unlock()
        guard !installed else { return }
        let observer = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { _ in
            invalidateCache()
        }
        lock.lock()
        if appearanceObserver == nil {
            appearanceObserver = observer
        } else {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        lock.unlock()
    }

    static func invalidateCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    static func pruneCache(running: Set<String>) {
        lock.lock()
        cache = cache.filter { running.contains($0.key) }
        lastKnownOriginX = lastKnownOriginX.filter { running.contains($0.key) }
        lock.unlock()
    }

    static func knownOriginX(for bundle: String) -> CGFloat? {
        lock.lock()
        let x = lastKnownOriginX[bundle]
        lock.unlock()
        return x
    }

    static func image(for bundle: String) -> NSImage {
        installAppearanceObserverIfNeeded()
        lock.lock()
        let cached = cache[bundle]
        lock.unlock()
        if let cached { return cached }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }

    /// Status items whose windows are not in any display's menu-bar strip.
    /// Used when icons are pushed off screen (macOS 26 and earlier). On macOS 27
    /// the native hider removes the windows, so the catalog is the list instead.
    static func offscreenStatusIcons() -> [DropdownIcon] {
        let windows = statusWindows()
        let screens = NSScreen.screens.map(\.frame)
        let primary = screens.first?.maxY ?? 0
        var order: [String] = []
        var names: [String: String] = [:]
        for window in windows {
            let appKit = appKitFrame(window.bounds, primaryHeight: primary)
            if isInMenuBar(appKit, screens: screens) { continue }
            guard names[window.bundleIdentifier] == nil else { continue }
            order.append(window.bundleIdentifier)
            names[window.bundleIdentifier] = window.name
        }
        return order.map { DropdownIcon(bundleIdentifier: $0, name: names[$0] ?? $0) }
    }

    /// Captures every current status-item window when Screen Recording is allowed.
    /// A no-op otherwise, so opening the strip never prompts by itself.
    static func refresh(completion: @escaping () -> Void) {
        installAppearanceObserverIfNeeded()
        let running = HiddenIconChoices.runningBundles()
        pruneCache(running: running)
        let windows = statusWindows()
        lock.lock()
        for window in windows {
            if let existing = lastKnownOriginX[window.bundleIdentifier] {
                lastKnownOriginX[window.bundleIdentifier] = min(existing, window.bounds.origin.x)
            } else {
                lastKnownOriginX[window.bundleIdentifier] = window.bounds.origin.x
            }
        }
        lock.unlock()
        guard isGrantedCapture else {
            DispatchQueue.main.async(execute: completion)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var shots: [String: NSImage] = [:]
            for window in windows {
                guard shots[window.bundleIdentifier] == nil,
                      let image = capture(window) else { continue }
                shots[window.bundleIdentifier] = image
            }
            if !shots.isEmpty {
                lock.lock()
                for (bundle, image) in shots { cache[bundle] = image }
                lock.unlock()
            }
            DispatchQueue.main.async(execute: completion)
        }
    }

    private static var isGrantedCapture: Bool { ScreenRecordingPermission.isGranted }

    /// One status-item window currently in the window list.
    struct ListedItem: Equatable {
        var bundleIdentifier: String
        var appName: String
        /// Window title when macOS provides one. Empty when the item has no title.
        var title: String
        var originX: CGFloat
    }

    static func listedItems() -> [ListedItem] {
        return statusWindows().map {
            ListedItem(bundleIdentifier: $0.bundleIdentifier, appName: $0.name, title: $0.title, originX: $0.bounds.origin.x)
        }
    }

    private struct StatusWindow {
        var bundleIdentifier: String
        var name: String
        var title: String
        var windowID: CGWindowID
        var bounds: CGRect
    }

    private static func statusWindows() -> [StatusWindow] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [] }
        let own = ProcessInfo.processInfo.processIdentifier
        var windows: [StatusWindow] = []
        for info in list {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != own, pid > 0,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == statusLayer,
                  let number = info[kCGWindowNumber as String] as? UInt32,
                  let bounds = rect(info[kCGWindowBounds as String]),
                  bounds.width >= 8, bounds.width <= 420, bounds.height >= 8, bounds.height <= 90,
                  let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                  let bundle = app.bundleIdentifier, !bundle.isEmpty else { continue }
            let title = (info[kCGWindowName as String] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            windows.append(StatusWindow(bundleIdentifier: bundle,
                                        name: app.localizedName ?? bundle,
                                        title: title,
                                        windowID: CGWindowID(number),
                                        bounds: bounds))
        }
        return windows
    }

    /// CGWindow bounds use a top-left origin. AppKit screens use bottom-left.
    static func appKitFrame(_ cg: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: cg.origin.x, y: primaryHeight - cg.origin.y - cg.height, width: cg.width, height: cg.height)
    }

    /// The menu bar, including a notched one, stays inside this top band.
    static func isInMenuBar(_ frame: CGRect, screens: [CGRect], barHeight: CGFloat = 64) -> Bool {
        screens.contains { screen in
            let strip = CGRect(x: screen.minX, y: screen.maxY - barHeight, width: screen.width, height: barHeight)
            return strip.intersects(frame)
        }
    }

    private static func rect(_ value: Any?) -> CGRect? {
        guard let dict = value as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: dict)
    }

    private static func capture(_ window: StatusWindow) -> NSImage? {
        let pointSize = CGSize(width: max(window.bounds.width, 1), height: max(window.bounds.height, 1))
        guard let cg = CGWindowListCreateImage(.null, .optionIncludingWindow, window.windowID,
                                               [.boundsIgnoreFraming, .bestResolution]),
              cg.width > 1, cg.height > 1 else { return nil }
        return NSImage(cgImage: cg, size: pointSize)
    }
}
