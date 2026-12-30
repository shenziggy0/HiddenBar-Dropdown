//
//  DropdownController.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import AppKit

/// What the strip asks of the rest of the app. The controller never hides or
/// presses icons itself.
struct DropdownHost {
    var icons: (_ includeAlwaysHidden: Bool) -> [DropdownIcon]
    var arrowFrame: () -> CGRect?
    var open: (_ bundle: String, _ done: @escaping (PaletteOpenResult) -> Void) -> Void
    var accessibilityGranted: () -> Bool
    var openAccessibilitySettings: () -> Void
    var screenRecordingGranted: () -> Bool
    var requestScreenRecording: () -> Void
    var screenRecordingBannerDismissed: () -> Bool = { false }
    var dismissScreenRecordingBanner: () -> Void = {}
    var expandInMenuBar: () -> Void = {}
    var openSettings: () -> Void = {}
    var unhide: (_ bundle: String) -> Void = { _ in }
    var image: (_ bundle: String) -> NSImage
    var refreshImages: (_ done: @escaping () -> Void) -> Void
    /// Retain the returned observation for the lifetime of the open strip.
    var observeApps: (_ refresh: @escaping () -> Void) -> AnyObject
}

/// Borderless panel under the arrow. Escape, a click outside, and a second
/// click on the arrow dismiss it. Left/Right arrows move focus and Return/Space
/// opens the selected app's own menu.
final class DropdownPanel: NSPanel {
    var onEscape: (() -> Void)?
    var onMoveSelection: ((Int) -> Void)?
    var onActivateSelection: (() -> Void)?

    init(content: NSView) {
        super.init(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = content
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: // Escape
            onEscape?()
        case 123: // Left arrow
            onMoveSelection?(-1)
        case 124: // Right arrow
            onMoveSelection?(1)
        case 36, 76, 49: // Return, Enter, Space
            onActivateSelection?()
        default:
            super.keyDown(with: event)
        }
    }
}

private enum DropdownStyle {
    static let cornerRadius: CGFloat = 16
    static let accent = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.161, green: 0.592, blue: 1.0, alpha: 1) // #2997FF
            : NSColor(srgbRed: 0.0, green: 0.443, blue: 0.890, alpha: 1) // #0071E3
    }
    static let primaryInk = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.961, green: 0.961, blue: 0.969, alpha: 1) // #F5F5F7
            : NSColor(srgbRed: 0.114, green: 0.114, blue: 0.122, alpha: 1) // #1D1D1F
    }
    static let secondaryInk = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.631, green: 0.631, blue: 0.651, alpha: 1)
            : NSColor(srgbRed: 0.431, green: 0.431, blue: 0.451, alpha: 1) // #6E6E73
    }
    static let border = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.10)
            : NSColor.black.withAlphaComponent(0.08)
    }
}

/// Menu-bar icon button inside the dropdown strip with quiet hover/selection
/// highlight and right-click option to move the app back to the menu bar.
final class DropdownIconButton: NSButton {
    var onUnhide: (() -> Void)?
    var isKeyboardSelected = false { didSet { updateHighlight(animated: false) } }
    private var isHovered = false { didSet { updateHighlight(animated: true) } }
    private var tracking: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard onUnhide != nil else { return nil }
        let menu = NSMenu()
        let item = NSMenuItem(title: "Move back to menu bar".localized, action: #selector(unhideClicked), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc private func unhideClicked() {
        onUnhide?()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateHighlight(animated: false)
    }

    private func updateHighlight(animated: Bool) {
        guard let layer else { return }
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let fill: NSColor
        if isKeyboardSelected {
            fill = DropdownStyle.accent.withAlphaComponent(0.18)
        } else if isHovered {
            fill = isDark
                ? NSColor.white.withAlphaComponent(0.12)
                : NSColor.black.withAlphaComponent(0.06)
        } else {
            fill = .clear
        }
        let border = isKeyboardSelected ? DropdownStyle.accent.withAlphaComponent(0.65).cgColor : NSColor.clear.cgColor
        let apply = {
            layer.backgroundColor = fill.cgColor
            layer.borderColor = border
            layer.borderWidth = self.isKeyboardSelected ? 1.25 : 0
        }
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
    }
}

final class DropdownController: NSObject {
    private let host: DropdownHost
    private var panel: DropdownPanel?
    private var monitors: [Any] = []
    private var appChanges: AnyObject?
    private var displayedIcons: [DropdownIcon] = []
    private var iconButtons: [DropdownIconButton] = []
    private var selectedIndex: Int?
    private var includeAlwaysHidden = false
    private var opening = DropdownOpening()
    private var statusText: String?
    private var offersExpandInMenuBar = false
    private var generation = 0

    init(host: DropdownHost) {
        self.host = host
    }

    var isVisible: Bool { panel != nil }

    /// True when the strip was opened to include the always-hidden group.
    var showsAlwaysHidden: Bool { isVisible && includeAlwaysHidden }

    func show(includeAlwaysHidden: Bool) {
        self.includeAlwaysHidden = includeAlwaysHidden
        opening.cancel()
        statusText = nil
        offersExpandInMenuBar = false
        selectedIndex = nil
        generation += 1
        let generation = self.generation
        appChanges = host.observeApps { [weak self] in
            self?.present(refreshOnly: true)
        }
        present()
        host.refreshImages { [weak self] in
            guard let self, generation == self.generation, self.isVisible else { return }
            self.present()
        }
    }

    func close() {
        generation += 1
        appChanges = nil
        displayedIcons = []
        iconButtons = []
        selectedIndex = nil
        removeMonitors()
        let closing = panel
        panel = nil
        opening.cancel()
        closing?.onEscape = nil
        closing?.onMoveSelection = nil
        closing?.onActivateSelection = nil
        closing?.orderOut(nil)
    }

    func toggle(includeAlwaysHidden: Bool) {
        if isVisible, self.includeAlwaysHidden == includeAlwaysHidden {
            close()
        } else {
            show(includeAlwaysHidden: includeAlwaysHidden)
        }
    }

    // MARK: Building

    private func present(refreshOnly: Bool = false) {
        let icons = host.icons(includeAlwaysHidden)
        if refreshOnly && icons == displayedIcons { return }
        displayedIcons = icons
        if let idx = selectedIndex, !icons.indices.contains(idx) {
            selectedIndex = icons.isEmpty ? nil : icons.count - 1
        }
        let screens = NSScreen.screens.map { PaletteScreen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        let arrow = host.arrowFrame()
        let screen = DropdownPlacement.screen(arrow: arrow, pointer: NSEvent.mouseLocation, screens: screens)
        let content = buildContent(icons: icons, maximumWidth: screen.map(DropdownPlacement.maximumWidth) ?? 800)
        let isNewPanel = self.panel == nil
        let panel: DropdownPanel
        if let existing = self.panel {
            existing.contentView = content
            panel = existing
        } else {
            panel = DropdownPanel(content: content)
            panel.onEscape = { [weak self] in self?.close() }
            panel.onMoveSelection = { [weak self] delta in self?.moveSelection(by: delta) }
            panel.onActivateSelection = { [weak self] in self?.activateSelection() }
            self.panel = panel
            installMonitors()
        }
        content.layoutSubtreeIfNeeded()
        var size = content.fittingSize
        if size.width < 20 || size.height < 20, let stack = content.subviews.first as? NSStackView {
            size = stack.fittingSize
        }
        let fitted = CGSize(width: max(size.width, 160), height: max(size.height, 44))
        if let screen {
            panel.setFrame(DropdownPlacement.frame(size: fitted, arrow: arrow, screen: screen), display: true)
        } else {
            panel.setContentSize(fitted)
        }
        if !refreshOnly {
            if isNewPanel && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.alphaValue = 0
                panel.makeKeyAndOrderFront(nil)
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().alphaValue = 1
                }
            } else {
                panel.alphaValue = 1
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    private func buildContent(icons: [DropdownIcon], maximumWidth: CGFloat) -> NSView {
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = DropdownStyle.cornerRadius
        effect.layer?.borderWidth = 1
        effect.layer?.borderColor = DropdownStyle.border.cgColor
        effect.layer?.masksToBounds = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let available = max(1, maximumWidth - stack.edgeInsets.left - stack.edgeInsets.right)
        func caption(_ text: String) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.preferredMaxLayoutWidth = min(available, 420)
            field.textColor = DropdownStyle.secondaryInk
            field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            return field
        }

        if !host.accessibilityGranted() {
            stack.addArrangedSubview(caption("Hidden Bar Dropdown needs Accessibility to press a hidden icon and open that app's menu.".localized))
            stack.addArrangedSubview(pillButton("Allow Accessibility to open these menus".localized,
                                                prominent: true, action: #selector(requestAccessibility)))
        }
        if !host.screenRecordingGranted() && !host.screenRecordingBannerDismissed() {
            stack.addArrangedSubview(caption("Allow Screen Recording to copy each hidden icon's picture into this strip. Until then you see the app icon. Nothing is recorded or sent. You may need to click the arrow again after allowing it.".localized))
            let actions = NSStackView(views: [
                pillButton("Show live icons".localized, prominent: true, action: #selector(requestScreenRecording)),
                pillButton("Dismiss".localized, prominent: false, action: #selector(dismissScreenRecordingBanner)),
            ])
            actions.orientation = .horizontal
            actions.spacing = 8
            stack.addArrangedSubview(actions)
        }
        if let statusText {
            stack.addArrangedSubview(caption(statusText))
            if offersExpandInMenuBar {
                stack.addArrangedSubview(pillButton("Expand in Menu Bar".localized,
                                                    prominent: false, action: #selector(expandInMenuBarClicked)))
            }
        }

        iconButtons = []
        if icons.isEmpty {
            let title = NSTextField(labelWithString: "No hidden icons".localized)
            title.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
            title.textColor = DropdownStyle.primaryInk
            stack.addArrangedSubview(title)
            stack.addArrangedSubview(caption("Turn on Hide in Settings, or Command-drag the arrow so hidden icons sit on its left.".localized))
            stack.addArrangedSubview(pillButton("Open Settings...".localized, prominent: false, action: #selector(openSettingsClicked)))
        } else {
            let buttons = icons.enumerated().map { index, icon in
                iconButton(icon, selected: selectedIndex == index)
            }
            iconButtons = buttons
            stack.addArrangedSubview(Self.iconRow(buttons, available: available))
        }

        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            stack.topAnchor.constraint(equalTo: effect.topAnchor),
            stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        let size = stack.fittingSize
        effect.frame = NSRect(origin: .zero, size: CGSize(width: max(size.width, 160), height: max(size.height, 44)))
        return effect
    }

    private func iconButton(_ icon: DropdownIcon, selected: Bool) -> DropdownIconButton {
        let button = DropdownIconButton()
        button.image = host.image(icon.bundleIdentifier)
        button.imageScaling = .scaleProportionallyDown
        button.isBordered = false
        button.bezelStyle = .shadowlessSquare
        button.setButtonType(.momentaryChange)
        button.toolTip = icon.name
        button.identifier = NSUserInterfaceItemIdentifier(icon.bundleIdentifier)
        button.target = self
        button.action = #selector(iconClicked(_:))
        button.setAccessibilityLabel(icon.name)
        button.isEnabled = !opening.pending
        button.isKeyboardSelected = selected
        button.onUnhide = { [weak self] in
            self?.host.unhide(icon.bundleIdentifier)
            self?.present()
        }
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    /// Account for every gap before shrinking. Below 22 pt, keep the buttons
    /// usable and give the row its own scroll bar, including for mouse users.
    static func iconRow(_ buttons: [NSButton], available: CGFloat) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 2
        let count = CGFloat(max(1, buttons.count))
        let gaps = row.spacing * (count - 1)
        let side = min(36, max(22, floor((available - gaps) / count)))
        for button in buttons {
            button.widthAnchor.constraint(equalToConstant: side).isActive = true
            button.heightAnchor.constraint(equalToConstant: side).isActive = true
            row.addArrangedSubview(button)
        }
        let width = side * count + gaps
        guard width > available else { return row }
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .legacy
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = false
        scroll.autohidesScrollers = false
        row.frame = NSRect(x: 0, y: 0, width: width, height: side)
        scroll.documentView = row
        let height = side + NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.widthAnchor.constraint(equalToConstant: available).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
        return scroll
    }

    private func pillButton(_ title: String, prominent: Bool, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        if prominent {
            button.bezelColor = DropdownStyle.accent
        }
        return button
    }

    // MARK: Keyboard navigation

    private func moveSelection(by delta: Int) {
        guard !iconButtons.isEmpty else { return }
        let next: Int
        if let current = selectedIndex {
            next = (current + delta + iconButtons.count) % iconButtons.count
        } else {
            next = delta >= 0 ? 0 : iconButtons.count - 1
        }
        selectedIndex = next
        for (idx, btn) in iconButtons.enumerated() {
            btn.isKeyboardSelected = (idx == next)
        }
        iconButtons[next].scrollToVisible(iconButtons[next].bounds)
    }

    private func activateSelection() {
        guard let idx = selectedIndex, iconButtons.indices.contains(idx) else { return }
        iconClicked(iconButtons[idx])
    }

    // MARK: Actions

    @objc private func iconClicked(_ sender: NSButton) {
        guard !opening.pending, let bundle = sender.identifier?.rawValue, !bundle.isEmpty else { return }
        let ticket = opening.begin()
        statusText = nil
        offersExpandInMenuBar = false
        present()
        host.open(bundle) { [weak self] result in
            guard let self, self.isVisible, self.opening.finish(ticket) else { return }
            switch result {
            case .opened:
                self.close()
            case .sensitive:
                self.statusText = "Hidden during Presentation mode.".localized
                self.offersExpandInMenuBar = false
                self.present()
            case .noItem, .noPress, .unavailable:
                self.statusText = "Its icon does not answer Accessibility. Expand in the menu bar to click it directly.".localized
                self.offersExpandInMenuBar = true
                self.present()
            }
        }
    }

    @objc private func requestAccessibility() {
        host.openAccessibilitySettings()
    }

    @objc private func requestScreenRecording() {
        host.requestScreenRecording()
    }

    @objc private func dismissScreenRecordingBanner() {
        host.dismissScreenRecordingBanner()
        present()
    }

    @objc private func expandInMenuBarClicked() {
        close()
        host.expandInMenuBar()
    }

    @objc private func openSettingsClicked() {
        close()
        host.openSettings()
    }

    // MARK: Dismissal

    private func installMonitors() {
        removeMonitors()
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.clicked(at: NSEvent.mouseLocation)
            return event
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            self?.clicked(at: NSEvent.mouseLocation)
        }
        if let local { monitors.append(local) }
        if let global { monitors.append(global) }
    }

    private func removeMonitors() {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
        monitors.removeAll()
    }

    private func clicked(at point: CGPoint) {
        guard let panel else { return }
        if panel.frame.contains(point) { return }
        // The arrow's own click toggles the strip; don't close it here or the
        // click would close and immediately open it again.
        if let arrow = host.arrowFrame(), arrow.insetBy(dx: -8, dy: -8).contains(point) { return }
        close()
    }
}
