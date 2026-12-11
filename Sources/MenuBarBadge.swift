import AppKit

/// Menu bar label drawn into one template image of constant point size.
/// SwiftUI `Text` in a `MenuBarExtra` remeasures on every tick. A padded string
/// does not stop that: `.monospacedDigit()` keeps spaces narrower than digits,
/// so 9% and 100% still move the clock.
enum MenuBarBadge {
    private static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .medium)
    private static let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.black,
        .kern: 0,
    ]
    private static let iconSide: CGFloat = 18
    private static let gap: CGFloat = 3
    private static let fieldGap: CGFloat = 5
    private static let rateSlot = slot(["100M", "1.2K", "  0B", "999K", "  —"])
    private static let percentSlot = slot(["100%", "  9%", "  —%"])
    private static let arrowSlot = slot(["↓", "↑"])
    private static var cache: (key: String, image: NSImage)?

    static func image(mode: MenuBarDisplay, cpu: String, down: String, up: String) -> NSImage {
        if mode == .icon { return MenuBarIcon.image }
        let key = "\(mode.rawValue)|\(cpu)|\(down)|\(up)"
        if let cache, cache.key == key { return cache.image }
        let image = render(mode: mode, cpu: cpu, down: down, up: up)
        cache = (key, image)
        return image
    }

    /// Samples that must share one image width. Used by `--label-sizes`.
    static func sampleWidthsMatch() -> Bool {
        let modes: [MenuBarDisplay] = [.cpu, .network, .compact]
        for mode in modes {
            let a = image(mode: mode, cpu: "  9%", down: "  9B", up: "1.2K").size
            let b = image(mode: mode, cpu: "100%", down: "100M", up: "999K").size
            if a != b { return false }
        }
        return true
    }

    private static func render(mode: MenuBarDisplay, cpu: String, down: String, up: String) -> NSImage {
        let width = canvasWidth(mode)
        let image = NSImage(size: NSSize(width: width, height: iconSide), flipped: false) { _ in
            MenuBarIcon.image.draw(in: NSRect(x: 0, y: 0, width: iconSide, height: iconSide))
            var x = iconSide + gap
            switch mode {
            case .icon:
                break
            case .cpu:
                draw(cpu, in: NSRect(x: x, y: 0, width: percentSlot, height: iconSide), alignRight: true)
            case .network:
                draw("↓", in: NSRect(x: x, y: 0, width: arrowSlot, height: iconSide), alignRight: false)
                x += arrowSlot
                draw(down, in: NSRect(x: x, y: 0, width: rateSlot, height: iconSide), alignRight: true)
                x += rateSlot + fieldGap
                draw("↑", in: NSRect(x: x, y: 0, width: arrowSlot, height: iconSide), alignRight: false)
                x += arrowSlot
                draw(up, in: NSRect(x: x, y: 0, width: rateSlot, height: iconSide), alignRight: true)
            case .compact:
                draw(cpu, in: NSRect(x: x, y: 0, width: percentSlot, height: iconSide), alignRight: true)
                x += percentSlot + fieldGap
                draw("↓", in: NSRect(x: x, y: 0, width: arrowSlot, height: iconSide), alignRight: false)
                x += arrowSlot
                draw(down, in: NSRect(x: x, y: 0, width: rateSlot, height: iconSide), alignRight: true)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Fathom"
        return image
    }

    private static func canvasWidth(_ mode: MenuBarDisplay) -> CGFloat {
        switch mode {
        case .icon:
            return iconSide
        case .cpu:
            return iconSide + gap + percentSlot + 2
        case .network:
            return iconSide + gap + arrowSlot + rateSlot + fieldGap + arrowSlot + rateSlot + 2
        case .compact:
            return iconSide + gap + percentSlot + fieldGap + arrowSlot + rateSlot + 2
        }
    }

    private static func draw(_ string: String, in rect: NSRect, alignRight: Bool) {
        let size = (string as NSString).size(withAttributes: attrs)
        let x = alignRight ? rect.maxX - size.width : rect.minX
        let y = (rect.height - (font.ascender - font.descender)) / 2 - font.descender
        (string as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
    }

    private static func slot(_ samples: [String]) -> CGFloat {
        samples.map { ceil((($0 as NSString).size(withAttributes: attrs).width)) }.max() ?? 0
    }
}
