//
//  DropdownLayout.swift
//  Hidden Bar
//
//  Copyright © 2026 Console Labs. All rights reserved.
//

import CoreGraphics

/// How a click on the arrow reveals hidden icons. Dropdown is the default:
/// a strip under the arrow. Inline is the original menu-bar widening.
enum ExpandPresentation: String {
    case dropdown
    case inline

    static let `default` = ExpandPresentation.dropdown

    init(storedValue: String?) {
        self = storedValue.flatMap(ExpandPresentation.init(rawValue:)) ?? .default
    }
}

/// One hidden app shown in the dropdown strip.
struct DropdownIcon: Equatable {
    var bundleIdentifier: String
    var name: String
}

/// Where the strip sits: centered under the arrow, on that arrow's display,
/// just below the menu bar. Coordinates are AppKit (origin bottom-left).
enum DropdownPlacement {
    static let edgeMargin: CGFloat = 8
    static let gapBelowMenuBar: CGFloat = 4

    static func frame(size: CGSize, arrow: CGRect?, pointer: CGPoint, screens: [PaletteScreen]) -> CGRect? {
        let screen: PaletteScreen?
        if let arrow, let match = screens.first(where: { $0.frame.intersects(arrow) }) {
            screen = match
        } else {
            screen = PalettePlacement.screen(for: pointer, in: screens)
        }
        guard let screen else { return nil }
        let area = screen.visibleFrame
        let minX = area.minX + edgeMargin
        let maxX = max(area.maxX - edgeMargin - size.width, minX)
        var x = maxX
        if let arrow, screen.frame.intersects(arrow) {
            x = min(max(arrow.midX - size.width / 2, minX), maxX)
        }
        let y = area.maxY - gapBelowMenuBar - size.height
        return CGRect(x: x, y: max(y, area.minY + edgeMargin), width: size.width, height: size.height)
    }
}
