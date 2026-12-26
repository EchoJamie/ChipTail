import SwiftUI

// MARK: - Byte Formatting

func formatBytes(_ bytes: UInt64) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .binary
    formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
    return formatter.string(fromByteCount: Int64(bytes))
}

func formatSpeed(_ bytesPerSecond: Double) -> String {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .binary
    formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
    return formatter.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
}

func formatUptime(_ interval: TimeInterval) -> String {
    let totalSeconds = Int(interval)
    let days = totalSeconds / 86400
    let hours = (totalSeconds % 86400) / 3600
    let minutes = (totalSeconds % 3600) / 60

    if days > 0 {
        return "\(days)d \(hours)h \(minutes)m"
    } else if hours > 0 {
        return "\(hours)h \(minutes)m"
    } else {
        return "\(minutes)m"
    }
}

func formatTemperature(_ celsius: Double?) -> String {
    guard let celsius else { return "Unavailable" }
    return String(format: "%.1f °C", celsius)
}

func formatFanSpeed(_ rpm: Double) -> String {
    String(format: "%.0f RPM", rpm)
}

// MARK: - Adaptive Colors (light + dark mode friendly)

func colorForUsage(_ value: Double) -> Color {
    switch value {
    case ..<0.60: return Color(red: 0.00, green: 0.48, blue: 1.00)   // Apple system blue
    case ..<0.80: return Color(red: 1.00, green: 0.58, blue: 0.00)   // Apple system orange
    default:      return Color(red: 1.00, green: 0.23, blue: 0.19)   // Apple system red
    }
}

func gradientForUsage(_ value: Double) -> LinearGradient {
    let base = colorForUsage(value)
    return LinearGradient(
        colors: [base.opacity(0.95), base],
        startPoint: .leading,
        endPoint: .trailing
    )
}
