import SwiftUI

// MARK: - Section Card

struct SectionCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Usage Bar

struct UsageBar: View {
    let value: Double   // 0 – 1
    var color: Color = .blue
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(Color.primary.opacity(0.08))

                RoundedRectangle(cornerRadius: height / 2)
                    .fill(color.gradient)
                    .frame(width: max(0, geo.size.width * clamp(value)))
                    .animation(.easeInOut(duration: 0.6), value: value)
            }
        }
        .frame(height: height)
    }

    private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
}

// MARK: - Sparkline

struct SparklineView: View {
    let data: [Double]
    var color: Color = .blue
    var maxValue: Double = 100

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Gradient fill
                closedPath(in: geo.size)
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.25), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                // Line stroke
                linePath(in: geo.size)
                    .stroke(color.opacity(0.7), lineWidth: 1.5)
            }
        }
    }

    private func linePath(in size: CGSize) -> Path {
        Path { path in
            guard data.count >= 2 else { return }
            let step = size.width / CGFloat(data.count - 1)

            for (i, value) in data.enumerated() {
                let x = CGFloat(i) * step
                let normalized = min(value / maxValue, 1.0)
                let y = size.height * (1 - normalized)
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else       { path.addLine(to: CGPoint(x: x, y: y)) }
            }
        }
    }

    private func closedPath(in size: CGSize) -> Path {
        guard data.count >= 2 else { return Path() }
        var path = linePath(in: size)
        let step = size.width / CGFloat(data.count - 1)
        path.addLine(to: CGPoint(x: CGFloat(data.count - 1) * step, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: size.height))
        path.closeSubpath()
        return path
    }
}

// MARK: - Detail Label

struct DetailLabel: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Core Bar (per-CPU mini bar)

struct CoreBar: View {
    let value: Double   // 0 – 1

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(coreColor.gradient)
                    .frame(height: max(2, geo.size.height * clamp(value)))
                    .animation(.easeInOut(duration: 0.5), value: value)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private var coreColor: Color {
        colorForUsage(value)
    }

    private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
}
