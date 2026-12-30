//
//  HiddenIconChoices.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import AppKit

/// Which menu-bar icons the user chose to hide, without dragging.
/// A key is the bundle id, or `bundle<tab>title` when one app has several items
/// and those items have distinct titles.
enum HiddenIconChoices {
    static let defaultsKey = "hiddenIconChoices"

    struct Record: Equatable {
        var bundleIdentifier: String
        var title: String
        var hidden: Bool
        var name: String
    }

    struct Row: Equatable {
        var key: String
        var bundleIdentifier: String
        var title: String
        var name: String
        var hidden: Bool
    }

    static func key(bundle: String, title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return bundle }
        return bundle + "\t" + trimmed
    }

    static func hiddenBundles() -> Set<String> {
        Set(records().values.filter(\.hidden).map(\.bundleIdentifier))
    }

    static func runningBundles() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { app in
            app.isTerminated ? nil : app.bundleIdentifier
        })
    }

    /// Saved choices and the last menu-bar read outlive the owning process.
    /// A running hidden app can have no window at all on macOS 27.
    static func effectivelyHiddenBundles(includeAlwaysHidden: Bool = true,
                                         running: Set<String> = runningBundles()) -> Set<String> {
        let pinned = UserDefaultsPinnedSections().sections
        var set = Set<String>()
        for bundle in hiddenBundles() {
            if let section = pinned[bundle] {
                if section == .visible { continue }
                if section == .alwaysHidden && !includeAlwaysHidden { continue }
            }
            set.insert(bundle)
        }
        for (bundle, section) in pinned {
            if section == .hidden || (includeAlwaysHidden && section == .alwaysHidden) {
                set.insert(bundle)
            }
        }
        #if HIDDENBAR_NATIVE_VISIBILITY
        for entry in MenuBarItemCatalog.shared.entries {
            if entry.section == .hidden || (includeAlwaysHidden && entry.section == .alwaysHidden) {
                set.insert(entry.bundleIdentifier)
            }
        }
        #endif
        for icon in MenuBarGlyphCapture.offscreenStatusIcons() {
            if !includeAlwaysHidden, pinned[icon.bundleIdentifier] == .alwaysHidden { continue }
            set.insert(icon.bundleIdentifier)
        }
        set.remove(Bundle.main.bundleIdentifier ?? "")
        return set.intersection(running)
    }

    /// Puts the Hide switches that are on back into the pinned hidden section.
    /// A click in the dropdown must not leave an app visible, and a previous
    /// click must not stay visible either. Keeps apps already in alwaysHidden there.
    static func reapplySavedHides() {
        let pinned = UserDefaultsPinnedSections().sections
        for bundle in hiddenBundles() where pinned[bundle] != .alwaysHidden {
            HiddenIconEnforcer.apply(bundle: bundle, hidden: true)
        }
    }

    /// Keeps saved Hide switches aligned when the user edits sections in the Icons tab.
    static func syncFromPinnedSection(bundle: String, hidden: Bool) {
        var all = records()
        var changed = false
        for (key, var record) in all where record.bundleIdentifier == bundle && record.hidden != hidden {
            record.hidden = hidden
            all[key] = record
            changed = true
        }
        if changed { write(all) }
    }

    /// Clears every saved Hide switch when the user resets all apps to visible.
    static func clearAllHidden() {
        var all = records()
        var changed = false
        for (key, var record) in all where record.hidden {
            record.hidden = false
            all[key] = record
            changed = true
        }
        if changed { write(all) }
    }

    static func name(for bundle: String) -> String? {
        if let record = records().values.first(where: { $0.bundleIdentifier == bundle && !$0.name.isEmpty }) {
            return record.name
        }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.localizedName
    }

    static func records() -> [String: Record] {
        guard let stored = AppDefaults.store.dictionary(forKey: defaultsKey) as? [String: [String: Any]] else { return [:] }
        var result: [String: Record] = [:]
        for (key, value) in stored {
            let bundle = value["bundle"] as? String ?? key
            let title = value["title"] as? String ?? ""
            let hidden = value["hidden"] as? Bool ?? false
            let name = value["name"] as? String ?? bundle
            result[key] = Record(bundleIdentifier: bundle, title: title, hidden: hidden, name: name)
        }
        return result
    }

    /// Writes one item and returns whether that app should now be hidden
    /// (any of its saved items is hidden).
    @discardableResult
    static func set(hidden: Bool, bundle: String, title: String, name: String) -> Bool {
        var all = records()
        let itemKey = key(bundle: bundle, title: title)
        all[itemKey] = Record(bundleIdentifier: bundle, title: title, hidden: hidden, name: name)
        write(all)
        return all.values.contains { $0.bundleIdentifier == bundle && $0.hidden }
    }

    /// Rows for the preferences list: icons in the menu bar right now, plus
    /// icons the user hid (their windows leave the list once macOS hides them).
    static func rows(running: Set<String> = runningBundles()) -> [Row] {
        let saved = records()
        let hidden = effectivelyHiddenBundles(running: running)
        var byKey: [String: Row] = [:]
        for row in liveRows(saved: saved) where running.contains(row.bundleIdentifier) {
            byKey[row.key] = row
        }
        for (key, record) in saved where record.hidden && hidden.contains(record.bundleIdentifier) && byKey[key] == nil {
            byKey[key] = Row(key: key, bundleIdentifier: record.bundleIdentifier, title: record.title,
                             name: record.name, hidden: true)
        }
        // Only synthesize a bundle row if no live or saved item represents it.
        let covered = Set(byKey.values.map(\.bundleIdentifier))
        for bundle in hidden where !covered.contains(bundle) {
            let itemKey = key(bundle: bundle, title: "")
            let record = saved[itemKey]
            byKey[itemKey] = Row(key: itemKey, bundleIdentifier: bundle, title: record?.title ?? "",
                                 name: record?.name ?? name(for: bundle) ?? bundle,
                                 hidden: rowIsHidden(bundle: bundle, title: "", saved: saved))
        }
        return byKey.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// A saved switch wins. Otherwise an app already in the hidden section is on.
    private static func rowIsHidden(bundle: String, title: String, saved: [String: Record]) -> Bool {
        let itemKey = key(bundle: bundle, title: title)
        if let record = saved[itemKey] { return record.hidden }
        if title.isEmpty, let record = saved[bundle] { return record.hidden }
        if let section = UserDefaultsPinnedSections().sections[bundle], section != .visible { return true }
        #if HIDDENBAR_NATIVE_VISIBILITY
        if let entry = MenuBarItemCatalog.shared.entry(for: bundle), entry.section != .visible { return true }
        #endif
        return false
    }

    private static func liveRows(saved: [String: Record]) -> [Row] {
        let items = MenuBarGlyphCapture.listedItems().sorted { $0.originX < $1.originX }
        var counts: [String: Int] = [:]
        for item in items { counts[item.bundleIdentifier, default: 0] += 1 }
        var seen: [String: Int] = [:]
        return items.map { item in
            var title = item.title
            if counts[item.bundleIdentifier, default: 0] > 1 && title.isEmpty {
                let index = seen[item.bundleIdentifier, default: 0] + 1
                seen[item.bundleIdentifier] = index
                title = String(index)
            }
            let itemKey = key(bundle: item.bundleIdentifier, title: title)
            return Row(key: itemKey, bundleIdentifier: item.bundleIdentifier, title: title,
                       name: item.appName, hidden: rowIsHidden(bundle: item.bundleIdentifier, title: title, saved: saved))
        }
    }

    private static func write(_ records: [String: Record]) {
        var stored: [String: [String: Any]] = [:]
        for (key, record) in records {
            stored[key] = ["bundle": record.bundleIdentifier, "title": record.title,
                           "hidden": record.hidden, "name": record.name]
        }
        AppDefaults.store.set(stored, forKey: defaultsKey)
    }
}

/// Applies a hide choice. On macOS 27 the native hider drops any app that is
/// not on its allow-list, which is what the pinned-section table already drives.
/// Command-drag is left in place for people who still want to move icons by hand.
enum HiddenIconEnforcer {
    static func apply(bundle: String, hidden: Bool) {
        guard MenuBarEngineFactory.usesNativeEngine() else { return }
        if !Preferences.pinnedSectionsEnabled {
            Preferences.pinnedSectionsEnabled = true
        }
        PinnedSectionEdits.set(hidden ? .hidden : .visible, for: bundle, in: UserDefaultsPinnedSections())
        var locks = UserDefaultsDragLocks()
        var bundles = locks.bundles
        if hidden { bundles.insert(bundle) } else { bundles.remove(bundle) }
        locks.bundles = bundles
    }
}

/// Observe runningApplications because launch/quit notifications skip menu-bar
/// agents without a Dock icon. Keep this observer only while a list is open.
final class MenuBarAppChanges {
    private var observation: NSKeyValueObservation?
    private var catalogObserver: NSObjectProtocol?
    private var pending = false
    private var launchRefresh: DispatchWorkItem?
    private let refresh: () -> Void

    init(refresh: @escaping () -> Void) {
        self.refresh = refresh
        observation = NSWorkspace.shared.observe(\.runningApplications, options: [.old, .new]) { [weak self] _, change in
            // Ignore churn from extensions and XPC services that own no icons.
            let apps = (change.oldValue ?? []) + (change.newValue ?? [])
            guard apps.isEmpty || apps.contains(where: {
                $0.bundleURL == nil || AccessibilityMenuBarInventory.mayOwnStatusItems(
                    bundleURL: $0.bundleURL, bundleIdentifier: $0.bundleIdentifier)
            }) else { return }
            let launched = change.kind != .removal
            DispatchQueue.main.async { [weak self] in
                self?.scheduleRefresh()
                if launched { self?.scheduleLaunchRefresh() }
            }
        }
        #if HIDDENBAR_NATIVE_VISIBILITY
        catalogObserver = NotificationCenter.default.addObserver(
            forName: .menuBarCatalogChanged, object: nil, queue: .main
        ) { [weak self] _ in self?.scheduleRefresh() }
        #endif
    }

    deinit {
        if let catalogObserver { NotificationCenter.default.removeObserver(catalogObserver) }
        launchRefresh?.cancel()
    }

    private func scheduleRefresh() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.pending = false
            self?.refresh()
        }
    }

    // A new process can register its status window after the workspace update.
    private func scheduleLaunchRefresh() {
        launchRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        launchRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
}

/// The preferences list: running menu-bar icons, each with a Hide switch.
final class HiddenIconsPickerView: NSView {
    static let maxListHeight: CGFloat = 240

    private let stack = NSStackView()
    private var appChanges: MenuBarAppChanges?
    private var pinnedObserver: NSObjectProtocol?
    private var displayedRows: [HiddenIconChoices.Row]?
    private var rowSwitches: [String: NSSwitch] = [:]
    private weak var listScrollView: NSScrollView?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
        setContentHuggingPriority(.required, for: .vertical)
        reload()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let pinnedObserver { NotificationCenter.default.removeObserver(pinnedObserver) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let name = NSWindow.didChangeOcclusionStateNotification
        NotificationCenter.default.removeObserver(self, name: name, object: nil)
        if let pinnedObserver {
            NotificationCenter.default.removeObserver(pinnedObserver)
            self.pinnedObserver = nil
        }
        appChanges = nil
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(updateObservation), name: name, object: window)
        pinnedObserver = NotificationCenter.default.addObserver(forName: .pinnedSectionsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
        }
        updateObservation()
    }

    @objc private func updateObservation() {
        guard window?.occlusionState.contains(.visible) == true else {
            appChanges = nil
            return
        }
        guard appChanges == nil else { return }
        appChanges = MenuBarAppChanges { [weak self] in self?.reload() }
        reload()
    }

    private func canUpdateInPlace(_ rows: [HiddenIconChoices.Row]) -> Bool {
        guard let previous = displayedRows, previous.count == rows.count else { return false }
        for (old, new) in zip(previous, rows) {
            guard old.key == new.key,
                  old.name == new.name,
                  old.title == new.title,
                  rowSwitches[new.key] != nil else { return false }
        }
        return true
    }

    func reload() {
        let rows = HiddenIconChoices.rows()
        guard displayedRows != rows else { return }
        if canUpdateInPlace(rows) {
            displayedRows = rows
            for row in rows {
                rowSwitches[row.key]?.state = row.hidden ? .on : .off
            }
            return
        }
        let savedListOrigin = listScrollView?.contentView.bounds.origin
        let savedOuterOrigin = enclosingScrollView?.contentView.bounds.origin
        displayedRows = rows
        listScrollView = nil
        rowSwitches.removeAll()
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        let native = MenuBarEngineFactory.usesNativeEngine()
        let caption = SettingsForm.caption((native
            ? "Turn on Hide to put that app in the dropdown and take it off the menu bar. Command-drag still works if you prefer it."
            : "Turn on Hide to show that app in the dropdown. Command-drag the arrow to push icons off the menu bar.").localized)
        stack.addArrangedSubview(caption)
        caption.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        if native {
            let limit = SettingsForm.caption("On this Mac, one app's menu-bar icons hide together.".localized)
            stack.addArrangedSubview(limit)
            limit.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        if rows.isEmpty {
            let empty = SettingsForm.caption("No menu bar icons found yet.".localized)
            stack.addArrangedSubview(empty)
            empty.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            return
        }

        let header = makeHeaderRow(native: native)
        stack.addArrangedSubview(header)
        header.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        let rowViews = rows.map(makeRow)
        let group = SettingsGroupView(rows: rowViews)
        group.drawsFrame = false
        let fittingHeight = group.fittingSize.height
        let container: NSView
        if fittingHeight > Self.maxListHeight {
            let document = SettingsFlippedView()
            document.translatesAutoresizingMaskIntoConstraints = false
            document.addSubview(group)
            let scroll = NSScrollView()
            scroll.translatesAutoresizingMaskIntoConstraints = false
            scroll.hasVerticalScroller = true
            scroll.hasHorizontalScroller = false
            scroll.autohidesScrollers = true
            scroll.scrollerStyle = .overlay
            scroll.drawsBackground = false
            scroll.borderType = .noBorder
            scroll.documentView = document
            NSLayoutConstraint.activate([
                group.topAnchor.constraint(equalTo: document.topAnchor),
                group.leadingAnchor.constraint(equalTo: document.leadingAnchor),
                group.trailingAnchor.constraint(equalTo: document.trailingAnchor),
                group.bottomAnchor.constraint(equalTo: document.bottomAnchor),
                document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
                scroll.heightAnchor.constraint(equalToConstant: Self.maxListHeight),
            ])
            listScrollView = scroll
            container = scroll
        } else {
            container = group
        }
        stack.addArrangedSubview(container)
        container.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        if savedListOrigin != nil || savedOuterOrigin != nil {
            layoutSubtreeIfNeeded()
            if let savedListOrigin, let scroll = listScrollView {
                scroll.layoutSubtreeIfNeeded()
                let docHeight = scroll.documentView?.frame.height ?? 0
                let clipHeight = scroll.contentView.bounds.height
                let maxY = max(0, docHeight - clipHeight)
                let clamped = NSPoint(x: savedListOrigin.x, y: min(max(0, savedListOrigin.y), maxY))
                scroll.contentView.scroll(to: clamped)
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            if let savedOuterOrigin, let outer = enclosingScrollView {
                let docHeight = outer.documentView?.frame.height ?? 0
                let clipHeight = outer.contentView.bounds.height
                let maxY = max(0, docHeight - clipHeight)
                let clamped = NSPoint(x: savedOuterOrigin.x, y: min(max(0, savedOuterOrigin.y), maxY))
                outer.contentView.scroll(to: clamped)
                outer.reflectScrolledClipView(outer.contentView)
            }
        }
    }

    private func makeHeaderRow(native: Bool) -> NSView {
        let appHeader = NSTextField(labelWithString: "Menu bar icons".localized)
        appHeader.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        appHeader.textColor = SettingsColors.secondaryInk

        let toggleHeader = NSTextField(labelWithString: (native ? "Hide" : "Show in dropdown").localized)
        toggleHeader.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        toggleHeader.textColor = SettingsColors.secondaryInk
        toggleHeader.alignment = .right

        let row = NSStackView(views: [appHeader, toggleHeader])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        appHeader.setContentHuggingPriority(.defaultLow, for: .horizontal)
        toggleHeader.setContentHuggingPriority(.required, for: .horizontal)
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private func makeRow(_ row: HiddenIconChoices.Row) -> NSView {
        let icon = NSImageView(image: MenuBarGlyphCapture.image(for: row.bundleIdentifier))
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 20).isActive = true

        var title = row.name
        if !row.title.isEmpty && row.title != row.name {
            title += " - " + row.title
        }
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize)
        label.textColor = SettingsColors.primaryInk
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let toggle = NSSwitch()
        toggle.state = row.hidden ? .on : .off
        toggle.controlSize = .small
        toggle.toolTip = "Hide".localized
        toggle.identifier = NSUserInterfaceItemIdentifier(row.key)
        toggle.target = self
        toggle.action = #selector(toggled(_:))
        rowSwitches[row.key] = toggle

        let line = NSStackView(views: [icon, label, toggle])
        line.orientation = .horizontal
        line.alignment = .centerY
        line.spacing = 10
        line.edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        line.translatesAutoresizingMaskIntoConstraints = false
        return line
    }

    @objc private func toggled(_ sender: NSSwitch) {
        guard let key = sender.identifier?.rawValue else { return }
        let rows = displayedRows ?? HiddenIconChoices.rows()
        guard let index = rows.firstIndex(where: { $0.key == key }) else { return }
        let row = rows[index]
        let hidden = sender.state == .on
        HiddenIconChoices.set(hidden: hidden, bundle: row.bundleIdentifier, title: row.title, name: row.name)
        // macOS 27 hides every icon of one app together, so the app is hidden
        // when any of its items is.
        let bundleHidden = HiddenIconChoices.hiddenBundles().contains(row.bundleIdentifier)
        if var updated = displayedRows {
            updated[index].hidden = hidden
            if MenuBarEngineFactory.usesNativeEngine() {
                for i in updated.indices where updated[i].bundleIdentifier == row.bundleIdentifier {
                    updated[i].hidden = bundleHidden
                    rowSwitches[updated[i].key]?.state = bundleHidden ? .on : .off
                }
            }
            displayedRows = updated
        }
        HiddenIconEnforcer.apply(bundle: row.bundleIdentifier, hidden: bundleHidden)
    }
}
