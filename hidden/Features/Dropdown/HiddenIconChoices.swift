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

    /// Every app that is hidden right now, whichever way it got there: the Hide
    /// switch, the pinned section, the last menu-bar read, or an icon sitting
    /// off the menu bar.
    static func effectivelyHiddenBundles() -> Set<String> {
        var set = hiddenBundles()
        for (bundle, section) in UserDefaultsPinnedSections().sections where section != .visible {
            set.insert(bundle)
        }
        #if HIDDENBAR_NATIVE_VISIBILITY
        for entry in MenuBarItemCatalog.shared.entries where entry.section != .visible {
            set.insert(entry.bundleIdentifier)
        }
        #endif
        for icon in MenuBarGlyphCapture.offscreenStatusIcons() {
            set.insert(icon.bundleIdentifier)
        }
        set.remove(Bundle.main.bundleIdentifier ?? "")
        return set
    }

    /// Puts the Hide switches that are on back into the pinned hidden section.
    /// A click in the dropdown must not leave an app visible, and a previous
    /// click must not stay visible either.
    static func reapplySavedHides() {
        for bundle in hiddenBundles() {
            HiddenIconEnforcer.apply(bundle: bundle, hidden: true)
        }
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
    static func rows() -> [Row] {
        let saved = records()
        var byKey: [String: Row] = [:]
        for row in liveRows(saved: saved) { byKey[row.key] = row }
        let covered = Set(byKey.values.map(\.bundleIdentifier))
        for bundle in effectivelyHiddenBundles() where !covered.contains(bundle) {
            let itemKey = key(bundle: bundle, title: "")
            let record = saved[itemKey] ?? saved[bundle]
            byKey[itemKey] = Row(key: itemKey, bundleIdentifier: bundle, title: record?.title ?? "",
                                 name: record?.name ?? name(for: bundle) ?? bundle,
                                 hidden: rowIsHidden(bundle: bundle, title: "", saved: saved))
        }
        for (key, record) in saved where record.hidden && byKey[key] == nil {
            byKey[key] = Row(key: key, bundleIdentifier: record.bundleIdentifier, title: record.title,
                             name: record.name, hidden: true)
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

/// The preferences list: running menu-bar icons, each with a Hide switch.
final class HiddenIconsPickerView: NSView {
    private let stack = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
        setContentHuggingPriority(.required, for: .vertical)
        reload()
    }

    required init?(coder: NSCoder) { fatalError() }

    func reload() {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        let native = MenuBarEngineFactory.usesNativeEngine()
        let caption = NSTextField(wrappingLabelWithString: (native
            ? "Turn on Hide to put that app in the dropdown and take it off the menu bar. Command-drag still works if you prefer it."
            : "Turn on Hide to show that app in the dropdown. Command-drag the arrow to push icons off the menu bar.").localized)
        caption.preferredMaxLayoutWidth = 420
        caption.textColor = .secondaryLabelColor
        caption.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        stack.addArrangedSubview(caption)
        if native {
            let limit = NSTextField(wrappingLabelWithString: "On this Mac, one app's menu-bar icons hide together.".localized)
            limit.preferredMaxLayoutWidth = 420
            limit.textColor = .secondaryLabelColor
            limit.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            stack.addArrangedSubview(limit)
        }

        let rows = HiddenIconChoices.rows()
        if rows.isEmpty {
            let empty = NSTextField(wrappingLabelWithString: "No menu bar icons found yet.".localized)
            empty.textColor = .secondaryLabelColor
            stack.addArrangedSubview(empty)
            return
        }
        for row in rows {
            stack.addArrangedSubview(makeRow(row))
        }
    }

    private func makeRow(_ row: HiddenIconChoices.Row) -> NSView {
        let icon = NSImageView(image: MenuBarGlyphCapture.image(for: row.bundleIdentifier))
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 20).isActive = true

        var title = row.name
        if !row.title.isEmpty && row.title != row.name {
            title += " — " + row.title
        }
        let label = NSTextField(labelWithString: title)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let toggle = NSSwitch()
        toggle.state = row.hidden ? .on : .off
        toggle.controlSize = .small
        toggle.toolTip = "Hide".localized
        toggle.identifier = NSUserInterfaceItemIdentifier(row.key)
        toggle.target = self
        toggle.action = #selector(toggled(_:))

        let line = NSStackView(views: [icon, label, toggle])
        line.orientation = .horizontal
        line.alignment = .centerY
        line.spacing = 8
        line.translatesAutoresizingMaskIntoConstraints = false
        line.widthAnchor.constraint(greaterThanOrEqualToConstant: 280).isActive = true
        return line
    }

    @objc private func toggled(_ sender: NSSwitch) {
        guard let key = sender.identifier?.rawValue else { return }
        let rows = HiddenIconChoices.rows()
        guard let row = rows.first(where: { $0.key == key }) else { return }
        let hidden = sender.state == .on
        HiddenIconChoices.set(hidden: hidden, bundle: row.bundleIdentifier, title: row.title, name: row.name)
        // macOS 27 hides every icon of one app together, so the app is hidden
        // when any of its items is.
        let bundleHidden = HiddenIconChoices.hiddenBundles().contains(row.bundleIdentifier)
        HiddenIconEnforcer.apply(bundle: row.bundleIdentifier, hidden: bundleHidden)
    }
}
