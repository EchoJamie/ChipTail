import SwiftUI

extension View {
    func panelSection() -> some View {
        padding(12)
            .background(.background.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary, lineWidth: 1))
    }
}

struct CapacityRow<Detail: View>: View {
    let title: String
    let icon: String
    let used: UInt64
    let total: UInt64
    let percent: Double
    let color: Color
    @ViewBuilder let detail: () -> Detail
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon).foregroundStyle(.secondary).frame(width: 16)
                    Text(title).fixedSize().layoutPriority(1)
                    GeometryReader { frame in
                        Capsule().fill(.primary.opacity(0.1))
                            .overlay(alignment: .leading) {
                                Capsule().fill(color)
                                    .frame(width: frame.size.width * min(1, percent / 100))
                            }
                    }
                    .frame(minWidth: 24, minHeight: 5, maxHeight: 5)
                    Text(total == 0 ? "—" : String(format: "%.1f%% · ", percent) + formatBytes(used) + " / " + formatBytes(total))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .layoutPriority(1)
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .medium))
                        .frame(width: 10).foregroundStyle(.secondary)
                }
                .font(.system(size: 12))
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? L("已展开", "Expanded") : L("已收起", "Collapsed"))
            if expanded {
                VStack(alignment: .leading, spacing: 5) { detail() }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 9)
            }
        }
    }
}

func panelButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .medium))
            .frame(width: 28, height: 26)
            .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
}
