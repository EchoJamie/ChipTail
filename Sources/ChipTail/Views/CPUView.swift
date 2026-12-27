import SwiftUI

struct CPUView: View {
    let cpu: CPUUsage
    let history: [CPUSample]

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("CPU 使用率", "CPU usage")).foregroundStyle(.secondary)
                    Text(history.isEmpty ? "—" : String(format: "%.1f%%", cpu.total))
                        .font(.system(size: 29, weight: .semibold, design: .rounded))
                }
                Spacer()
                trend.frame(width: 184, height: 48)
                    .help(L("最近两分钟的 CPU 使用率", "CPU usage over the last two minutes"))
            }
            HStack(spacing: 6) {
                Text(L("系统", "System")).foregroundStyle(.secondary)
                Text(history.isEmpty ? "—" : String(format: "%.1f%%", cpu.system))
                Spacer(minLength: 0)
                Text(L("用户", "User")).foregroundStyle(.secondary)
                Text(history.isEmpty ? "—" : String(format: "%.1f%%", cpu.user))
                Spacer(minLength: 0)
                if cpu.coreCount > 0 {
                    Text(L("\(cpu.coreCount) 核", "\(cpu.coreCount) cores")).foregroundStyle(.secondary)
                    let width = min(80, CGFloat(cpu.coreCount) * 6)
                    coreBars.frame(minWidth: min(48, width), maxWidth: width)
                        .frame(height: 16)
                }
            }
            .lineLimit(1)
        }
        .font(.system(size: 12))
        .padding(.vertical, 12)
    }

    private var coreBars: some View {
        GeometryReader { frame in
            let width = frame.size.width / CGFloat(max(1, cpu.coreCount))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(cpu.coreUsages.enumerated()), id: \.offset) { index, usage in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(.orange)
                        .frame(width: width * 0.72, height: max(1, frame.size.height * usage / 100))
                        .frame(width: width, height: frame.size.height, alignment: .bottom)
                        .help(String(format: "CPU %d · %.1f%%", index + 1, usage))
                }
            }
        }
    }

    private var trend: some View {
        Canvas { context, size in
            guard let first = history.first, let last = history.last else { return }
            let width = size.width - 6
            let height = size.height - 6
            func x(_ sample: CPUSample) -> CGFloat {
                3 + width * sample.position(endingAt: last.time)
            }
            var line = Path()
            for (index, sample) in history.enumerated() {
                let point = CGPoint(x: x(sample), y: 3 + height * (1 - min(1, max(0, sample.usage / 100))))
                if index == 0 { line.move(to: point) }
                else { line.addLine(to: point) }
            }
            if history.count > 1 {
                var fill = line
                fill.addLine(to: CGPoint(x: width + 3, y: size.height))
                fill.addLine(to: CGPoint(x: x(first), y: size.height))
                fill.closeSubpath()
                let gradient = Gradient(colors: [.orange.opacity(0.32), .orange.opacity(0.02)])
                context.fill(fill, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(.orange), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            }
            if let end = line.currentPoint {
                context.fill(Path(ellipseIn: CGRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)), with: .color(.orange))
            }
        }
    }
}
