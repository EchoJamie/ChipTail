import SwiftUI

struct CPUView: View {
    let cpu: CPUUsage
    let history: [Double]

    var body: some View {
        SectionCard {
            // Header row
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "cpu")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.blue)
                Text("CPU")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(String(format: "%.1f%%", cpu.total))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(colorForUsage(cpu.total / 100))
                    .contentTransition(.numericText())
            }

            // Progress bar
            UsageBar(value: cpu.total / 100, color: colorForUsage(cpu.total / 100))

            // Sparkline history
            SparklineView(data: history, color: .blue)
                .frame(height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            // Detail metrics
            HStack(spacing: 0) {
                DetailLabel(title: "System", value: String(format: "%.1f%%", cpu.system))
                Spacer()
                DetailLabel(title: "User", value: String(format: "%.1f%%", cpu.user))
                Spacer()
                DetailLabel(title: "Idle", value: String(format: "%.1f%%", cpu.idle))
                Spacer()
                DetailLabel(title: "Cores", value: "\(cpu.coreCount)")
            }

            // Per-core mini bars
            if !cpu.coreUsages.isEmpty {
                HStack(spacing: 2) {
                    ForEach(Array(cpu.coreUsages.enumerated()), id: \.offset) { _, usage in
                        CoreBar(value: usage / 100)
                    }
                }
                .frame(height: 20)
            }
        }
    }
}
