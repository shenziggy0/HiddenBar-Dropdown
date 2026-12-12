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
    var image: (_ bundle: String) -> NSImage
    var refreshImages: (_ done: @escaping () -> Void) -> Void
    /// Retain the returned observation for the lifetime of the open strip.
    var observeApps: (_ refresh: @escaping () -> Void) -> AnyObject
}

/// Borderless panel under the arrow. Escape, a click outside, and a second
/// click on the arrow dismiss it. Clicking an icon opens that app's own menu.
final class DropdownPanel: NSPanel {
    var onEscape: (() -> Void)?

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
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        super.keyDown(with: event)
    }
}

final class DropdownController: NSObject {
    private let host: DropdownHost
    private var panel: DropdownPanel?
    private var monitors: [Any] = []
    private var appChanges: AnyObject?
    private var displayedIcons: [DropdownIcon] = []
    private var includeAlwaysHidden = false
    private var opening = DropdownOpening()
    private var statusText: String?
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
        removeMonitors()
        let closing = panel
        panel = nil
        opening.cancel()
        closing?.onEscape = nil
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
        let screens = NSScreen.screens.map { PaletteScreen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        let arrow = host.arrowFrame()
        let screen = DropdownPlacement.screen(arrow: arrow, pointer: NSEvent.mouseLocation, screens: screens)
        let content = buildContent(icons: icons, maximumWidth: screen.map(DropdownPlacement.maximumWidth) ?? 800)
        let panel: DropdownPanel
        if let existing = self.panel {
            existing.contentView = content
            panel = existing
        } else {
            panel = DropdownPanel(content: content)
            panel.onEscape = { [weak self] in self?.close() }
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
        if !refreshOnly { panel.makeKeyAndOrderFront(nil) }
    }

    private func buildContent(icons: [DropdownIcon], maximumWidth: CGFloat) -> NSView {
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 12
        effect.layer?.masksToBounds = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let available = max(1, maximumWidth - stack.edgeInsets.left - stack.edgeInsets.right)
        func caption(_ text: String) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.preferredMaxLayoutWidth = min(available, 420)
            field.textColor = .secondaryLabelColor
            field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            return field
        }

        if !host.accessibilityGranted() {
            stack.addArrangedSubview(caption("Hidden Bar Dropdown needs Accessibility to press a hidden icon and open that app's menu.".localized))
            stack.addArrangedSubview(textButton("Allow Accessibility to open these menus".localized,
                                                action: #selector(requestAccessibility)))
        }
        if !host.screenRecordingGranted() {
            stack.addArrangedSubview(caption("Allow Screen Recording to copy each hidden icon's picture into this strip. Until then you see the app icon. Nothing is recorded or sent. You may need to click the arrow again after allowing it.".localized))
            stack.addArrangedSubview(textButton("Show live icons".localized, action: #selector(requestScreenRecording)))
        }
        if let statusText {
            stack.addArrangedSubview(caption(statusText))
        }

        if icons.isEmpty {
            stack.addArrangedSubview(caption("No hidden icons".localized))
            stack.addArrangedSubview(caption("Drag the arrow so the icons you want to hide sit on its hidden side.".localized))
        } else {
            stack.addArrangedSubview(Self.iconRow(icons.map(iconButton), available: available))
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

    private func iconButton(_ icon: DropdownIcon) -> NSButton {
        let button = NSButton()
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

    private func textButton(_ title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.controlSize = .small
        return button
    }

    // MARK: Actions

    @objc private func iconClicked(_ sender: NSButton) {
        guard !opening.pending, let bundle = sender.identifier?.rawValue, !bundle.isEmpty else { return }
        let ticket = opening.begin()
        statusText = nil
        present()
        host.open(bundle) { [weak self] result in
            guard let self, self.isVisible, self.opening.finish(ticket) else { return }
            switch result {
            case .opened:
                self.close()
            case .sensitive:
                self.statusText = "Its icon does not answer Accessibility. Click the arrow to show everything, then click its icon.".localized
                self.present()
            case .noItem, .noPress, .unavailable:
                self.statusText = "Its icon does not answer Accessibility. Click the arrow to show everything, then click its icon.".localized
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
