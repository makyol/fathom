import AppKit

/// Menu bar label drawn into one template image of constant point size.
/// The status item must not remeasure when a number gains a digit. The font
/// is the menu bar's own tabular system font, not a monospaced face.
enum MenuBarBadge {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    private static let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.black,
        .kern: 0,
    ]
    /// Status items scale any image taller than this, which shrinks the type.
    private static let canvasHeight: CGFloat = 18
    private static let iconSide: CGFloat = 16
    private static let gap: CGFloat = 4
    private static let fieldGap: CGFloat = 6
    private static let arrowSlot = slot(["↓", "↑"]) + 1
    private static let rateSlot = slot(["100M", "1.2K", "\u{2007}\u{2007}0B", "999K", "\u{2007}\u{2007}—"])
    private static let percentSlot = slot(["100%", "\u{2007}\u{2007}9%", "\u{2007}\u{2007}—%"])
    private static var cache: (key: String, image: NSImage)?

    static func image(mode: MenuBarDisplay, cpu: String, down: String, up: String) -> NSImage {
        if mode == .icon { return MenuBarIcon.image }
        let key = "\(mode.rawValue)|\(cpu)|\(down)|\(up)"
        if let cache, cache.key == key { return cache.image }
        let image = render(mode: mode, cpu: figures(cpu), down: figures(down), up: figures(up))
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

    static func exportPreview(to url: URL) {
        let badge = image(mode: .network, cpu: " 20%", down: " 14K", up: "400B")
        let canvas = NSImage(size: NSSize(width: badge.size.width + 16, height: 28), flipped: false) { rect in
            NSColor(white: 0.93, alpha: 1).setFill()
            rect.fill()
            let y = (rect.height - badge.size.height) / 2
            badge.draw(in: NSRect(x: 8, y: y, width: badge.size.width, height: badge.size.height))
            return true
        }
        guard let tiff = canvas.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }

    private static func render(mode: MenuBarDisplay, cpu: String, down: String, up: String) -> NSImage {
        let width = canvasWidth(mode)
        let image = NSImage(size: NSSize(width: width, height: canvasHeight), flipped: false) { _ in
            let iconY = (canvasHeight - iconSide) / 2
            MenuBarIcon.image.draw(in: NSRect(x: 0, y: iconY, width: iconSide, height: iconSide))
            var x = iconSide + gap
            switch mode {
            case .icon:
                break
            case .cpu:
                draw(cpu, at: x)
            case .network:
                draw("↓", at: x)
                x += arrowSlot
                draw(trimPad(down), at: x)
                x += rateSlot + fieldGap
                draw("↑", at: x)
                x += arrowSlot
                draw(trimPad(up), at: x)
            case .compact:
                draw(cpu, at: x)
                x += percentSlot + fieldGap
                draw("↓", at: x)
                x += arrowSlot
                draw(trimPad(down), at: x)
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

    /// Baseline sits so the digit caps line up with the menu bar clock.
    private static func draw(_ string: String, at x: CGFloat) {
        let baseline = (canvasHeight - font.capHeight) / 2
        (string as NSString).draw(at: NSPoint(x: x, y: baseline), withAttributes: attrs)
    }

    private static func trimPad(_ string: String) -> String {
        String(string.drop(while: { $0 == " " || $0 == "\u{2007}" }))
    }

    private static func figures(_ string: String) -> String {
        string.replacingOccurrences(of: " ", with: "\u{2007}")
    }

    private static func slot(_ samples: [String]) -> CGFloat {
        samples.map { ceil(($0 as NSString).size(withAttributes: attrs).width) }.max() ?? 0
    }
}
