// Exercise the real views offscreen without creating a status item or touching other apps.
import AppKit

func check(_ value: Bool, _ message: String) {
    guard value else {
        print("FAIL " + message)
        exit(1)
    }
}

_ = NSApplication.shared
let primary = PaletteScreen(frame: CGRect(x: 0, y: 0, width: 1600, height: 900),
                            visibleFrame: CGRect(x: 0, y: 0, width: 1600, height: 870))
let narrow = PaletteScreen(frame: CGRect(x: -400, y: 0, width: 400, height: 700),
                           visibleFrame: CGRect(x: -380, y: 20, width: 380, height: 650))
let arrow = CGRect(x: -20, y: 675, width: 20, height: 25)
let screens = [primary, narrow]
check(DropdownPlacement.screen(arrow: arrow, pointer: .zero, screens: screens) == narrow, "arrow display")
check(DropdownPlacement.screen(arrow: nil, pointer: CGPoint(x: -25, y: 50), screens: screens) == narrow, "pointer display")
let frame = DropdownPlacement.frame(size: CGSize(width: 4800, height: 70), arrow: arrow, screen: narrow)
check(narrow.visibleFrame.contains(frame) && frame.width == 364, "panel margins")
let available = frame.width - 16
for count in [1, 10, 14, 15, 120] {
    let buttons = (0..<count).map { _ -> NSButton in
        let button = NSButton()
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = false
        return button
    }
    let view = DropdownController.iconRow(buttons, available: available)
    let size = view.fittingSize
    check(size.width <= available && size.width > 0, "row width at \(count)")
    view.frame = CGRect(origin: .zero, size: size)
    view.layoutSubtreeIfNeeded()
    let scroll = view as? NSScrollView
    check((scroll != nil) == (count >= 15), "scroll threshold at \(count)")
    let row = scroll?.documentView ?? view
    row.layoutSubtreeIfNeeded()
    check(buttons.allSatisfy { $0.frame.width >= 22 && $0.frame.width <= 36 }, "button size at \(count)")
    check(buttons.last!.frame.maxX == row.bounds.maxX, "no clipping at \(count)")
    if let scroll {
        check(scroll.contentSize.height >= 22, "scroller overlaps buttons")
        scroll.contentView.scroll(to: NSPoint(x: row.bounds.width - scroll.contentSize.width, y: 0))
        check(scroll.documentVisibleRect.contains(buttons.last!.frame), "last icon reachable")
    }
}
print("PASS placement and scrolling, 1/10/14/15/120 icons")

var pending = DropdownOpening()
let dismissed = pending.begin()
pending.cancel()
check(!pending.finish(dismissed), "dismissed result")
let latest = pending.begin()
check(!pending.finish(dismissed) && pending.pending, "previous click must not consume newer one")
check(pending.finish(latest) && !pending.finish(latest), "one completion per click")
print("PASS late and duplicate click completions")

// Real run loop and button visibility, using only this process's own control.
let button = NSButton()
button.isHidden = true
var timing = PaletteRevealSession.Timing()
timing.sessionCap = 0.6
let reveal = PaletteRevealSession(
    timing: timing,
    now: { ProcessInfo.processInfo.systemUptime },
    after: { delay, step in DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: step) },
    allow: { _, done in
        button.isHidden = false
        done(.lifted)
    },
    press: { _, done in
        button.performClick(nil)
        done(.pressed)
    },
    menuIsOpen: { _ in button.menu?.highlightedItem != nil },
    appIsActive: { _ in NSApp.isActive },
    restore: { button.isHidden = true })
let owner = ProcessInfo.processInfo.processName
var results: [PaletteOpenResult] = []
reveal.open(bundle: owner) { results.append($0) }
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
reveal.open(bundle: owner) { results.append($0) }
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
check(reveal.isActive && !button.isHidden, "first timer hid the newer click")
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
check(!reveal.isActive && button.isHidden && results == [.opened, .opened], "latest timer cleanup")
print("PASS superseded timer and current timer")
