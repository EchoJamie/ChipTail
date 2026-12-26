import SwiftUI

struct MemoryView: View {
    let memory: MemoryUsage

    var body: some View {
        SectionCard {
            // Header
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "memorychip")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.purple)
                Text("Memory")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(String(format: "%.1f%%", memory.usedPercentage))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(colorForUsage(memory.usedPercentage / 100))
                    .contentTransition(.numericText())
            }

            // Usage bar
            UsageBar(
                value: memory.usedPercentage / 100,
                color: colorForUsage(memory.usedPercentage / 100)
            )

            // Breakdown - row 1
            HStack(spacing: 0) {
                DetailLabel(title: "Used", value: formatBytes(memory.used))
                Spacer()
                DetailLabel(title: "Free", value: formatBytes(memory.free))
                Spacer()
                DetailLabel(title: "Total", value: formatBytes(memory.total))
            }

            // Breakdown - row 2
            HStack(spacing: 0) {
                DetailLabel(title: "Active", value: formatBytes(memory.active))
                Spacer()
                DetailLabel(title: "Wired", value: formatBytes(memory.wired))
                Spacer()
                DetailLabel(title: "Compressed", value: formatBytes(memory.compressed))
            }

            // Memory composition bar
            MemoryCompositionBar(memory: memory)
                .frame(height: 8)
        }
    }
}

// MARK: - Memory Composition Bar

/// Shows a stacked bar with active / wired / compressed / free segments
private struct MemoryCompositionBar: View {
    let memory: MemoryUsage

    var body: some View {
        GeometryReader { geo in
            let total = max(Double(memory.total), 1)
            let w = geo.size.width

            HStack(spacing: 1) {
                // Active
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.blue.opacity(0.7))
                    .frame(width: w * CGFloat(Double(memory.active) / total))

                // Wired
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.red.opacity(0.5))
                    .frame(width: w * CGFloat(Double(memory.wired) / total))

                // Compressed
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.orange.opacity(0.5))
                    .frame(width: w * CGFloat(Double(memory.compressed) / total))

                // Free
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.primary.opacity(0.08))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
