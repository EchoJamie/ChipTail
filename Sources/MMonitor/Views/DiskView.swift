import SwiftUI

struct DiskView: View {
    let disk: DiskUsage

    var body: some View {
        SectionCard {
            // Header
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.orange)
                Text(disk.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text(String(format: "%.1f%%", disk.usedPercentage))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(colorForUsage(disk.usedPercentage / 100))
                    .contentTransition(.numericText())
            }

            // Usage bar
            UsageBar(
                value: disk.usedPercentage / 100,
                color: colorForUsage(disk.usedPercentage / 100)
            )

            // Details
            HStack(spacing: 0) {
                DetailLabel(title: "Used", value: formatBytes(disk.used))
                Spacer()
                DetailLabel(title: "Free", value: formatBytes(disk.free))
                Spacer()
                DetailLabel(title: "Total", value: formatBytes(disk.total))
            }
        }
    }
}
