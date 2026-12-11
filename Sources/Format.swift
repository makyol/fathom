import Foundation

enum Format {
    static let memory: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowedUnits = [.useMB, .useGB, .useTB]
        return formatter
    }()

    static let disk: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useMB, .useGB, .useTB]
        return formatter
    }()

    /// Decimal units, matching how people read network speeds.
    static func rate(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        switch value {
        case ..<1000:
            return "\(Int(value.rounded())) B/s"
        case ..<10_000:
            return String(format: "%.1f KB/s", value / 1_000)
        case ..<1_000_000:
            return String(format: "%.0f KB/s", value / 1_000)
        case ..<10_000_000:
            return String(format: "%.1f MB/s", value / 1_000_000)
        case ..<1_000_000_000:
            return String(format: "%.0f MB/s", value / 1_000_000)
        default:
            return String(format: "%.1f GB/s", value / 1_000_000_000)
        }
    }

    /// Menu bar form. Always 4 characters so 9K and 100K occupy the same width.
    static func rateCompact(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        let scaled: Double
        let unit: String
        switch value {
        case ..<1000:
            scaled = value
            unit = "B"
        case ..<1_000_000:
            scaled = value / 1_000
            unit = "K"
        case ..<1_000_000_000:
            scaled = value / 1_000_000
            unit = "M"
        default:
            scaled = value / 1_000_000_000
            unit = "G"
        }
        if scaled >= 1, scaled < 10, unit != "B" {
            return String(format: "%3.1f%@", scaled, unit)
        }
        return String(format: "%3.0f%@", min(scaled.rounded(), 999), unit)
    }

    /// Menu bar percent. Always 4 characters: "  9%", " 86%", "100%".
    static func percentMenu(_ fraction: Double) -> String {
        let value = min(100, max(0, fraction) * 100).rounded()
        return String(format: "%3.0f%%", value)
    }

    static func percent(_ fraction: Double) -> String {
        let value = max(0, fraction) * 100
        if value < 10 { return String(format: "%.1f%%", value) }
        return String(format: "%.0f%%", value)
    }

    static func load(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}
