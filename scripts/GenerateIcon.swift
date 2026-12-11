import AppKit
import Foundation

/// Renders Fathom's app icon: a warm gauge on an ink field.
/// macOS applies the squircle mask, so the mark stays inside the center.
enum IconArt {
    static func draw(in rect: NSRect) {
        let ink = NSColor(srgbRed: 0.106, green: 0.114, blue: 0.129, alpha: 1)
        let paper = NSColor(srgbRed: 0.910, green: 0.882, blue: 0.839, alpha: 1)
        let track = paper.withAlphaComponent(0.16)

        ink.setFill()
        NSBezierPath(rect: rect).fill()

        let side = min(rect.width, rect.height)
        let center = NSPoint(x: rect.midX, y: rect.midY)
        let radius = side * 0.27
        let small = side <= 32
        let arcWidth = max(small ? 2.2 : 8, side * 0.055)
        let trackWidth = max(1, arcWidth * 0.55)

        let ring = NSBezierPath()
        ring.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        ring.lineWidth = trackWidth
        track.setStroke()
        ring.stroke()

        let arc = NSBezierPath()
        // 0° is east. Clockwise from 200° to 340° crosses the top — a gauge, open at the bottom.
        arc.appendArc(withCenter: center, radius: radius, startAngle: 200, endAngle: 340, clockwise: true)
        arc.lineWidth = arcWidth
        arc.lineCapStyle = .round
        paper.setStroke()
        arc.stroke()

        let hub = side * (small ? 0.045 : 0.028)
        paper.setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - hub, y: center.y - hub, width: hub * 2, height: hub * 2)).fill()
    }

    static func bitmap(pixels: Int) -> NSBitmapImageRep {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fatalError("bitmap")
        }
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    static func png(pixels: Int) -> Data {
        guard let data = bitmap(pixels: pixels).representation(using: .png, properties: [:]) else {
            fatalError("png")
        }
        return data
    }
}

let args = CommandLine.arguments
guard args.count == 3 else {
    fputs("usage: GenerateIcon AppIcon.icns AppIcon-1024.png\n", stderr)
    exit(1)
}

let icnsURL = URL(fileURLWithPath: args[1])
let marketingURL = URL(fileURLWithPath: args[2])
let iconset = icnsURL.deletingLastPathComponent().appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]
for (name, pixels) in sizes {
    try IconArt.png(pixels: pixels).write(to: iconset.appendingPathComponent(name))
}
try IconArt.png(pixels: 1024).write(to: marketingURL)

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", icnsURL.path]
try task.run()
task.waitUntilExit()
guard task.terminationStatus == 0 else { exit(task.terminationStatus) }
try? FileManager.default.removeItem(at: iconset)
