import Foundation

func L(_ zh: String, _ en: String) -> String {
    Preferences.shared.language.isChinese ? zh : en
}

func formatBytes(_ bytes: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .binary)
}

func formatSpeed(_ speed: Double) -> String {
    var value = speed
    var unit = 0
    let units = ["B", "KB", "MB", "GB", "TB"]
    while value >= 1024 && unit < units.count - 1 {
        value /= 1024
        unit += 1
    }
    return String(format: value < 10 && unit > 0 ? "%.1f" : "%.0f", value) + " " + units[unit] + "/s"
}

func formatUptime(_ interval: TimeInterval) -> String {
    let minutes = Int(interval) / 60
    let days = minutes / 1440, hours = minutes / 60 % 24
    let d = days > 0 ? L("\(days) 天 ", "\(days)d ") : ""
    let h = minutes >= 60 ? L("\(hours) 小时 ", "\(hours)h ") : ""
    return d + h + L("\(minutes % 60) 分", "\(minutes % 60)m")
}

func formatFanSpeed(_ rpm: Double) -> String {
    "\(Int(rpm.rounded()).formatted()) RPM"
}
