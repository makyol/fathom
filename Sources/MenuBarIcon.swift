import AppKit

enum MenuBarIcon {
    /// Template image. macOS tints it for the current menu bar.
    static let image: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 1.35, dy: 1.35))
            ring.lineWidth = 1.35
            ring.stroke()

            let center = NSPoint(x: rect.midX, y: rect.midY)
            let angle = 58.0 * Double.pi / 180
            let length = 5.1
            let needle = NSBezierPath()
            needle.move(to: center)
            needle.line(to: NSPoint(
                x: center.x + CGFloat(cos(angle) * length),
                y: center.y + CGFloat(sin(angle) * length)
            ))
            needle.lineWidth = 1.45
            needle.lineCapStyle = .round
            needle.stroke()

            let hub: CGFloat = 1.15
            NSBezierPath(ovalIn: NSRect(x: center.x - hub, y: center.y - hub, width: hub * 2, height: hub * 2)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Fathom"
        return image
    }()
}
