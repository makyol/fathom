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

    /// Fixed-width-ish menu bar form: 1.2M, 86K, 400B.
    static func rateCompact(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        switch value {
        case ..<1000:
            return "\(Int(value.rounded()))B"
        case ..<10_000:
            return String(format: "%.1fK", value / 1_000)
        case ..<1_000_000:
            return String(format: "%.0fK", value / 1_000)
        case ..<10_000_000:
            return String(format: "%.1fM", value / 1_000_000)
        case ..<1_000_000_000:
            return String(format: "%.0fM", value / 1_000_000)
        default:
            return String(format: "%.1fG", value / 1_000_000_000)
        }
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
