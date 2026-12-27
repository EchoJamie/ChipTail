import SwiftUI

struct FanView: View {
    let thermal: ThermalUsage
    @ObservedObject private var session = FanControlSession.shared
    @State private var draft: Double?

    private var mode: String {
        switch session.pending {
        case .automatic: return L("正在恢复…", "Restoring…")
        case .manual: return session.appliedRPM == nil ? L("等待授权…", "Authorizing…") : L("正在应用…", "Applying…")
        case nil: break
        }
        if session.needsRecovery { return L("恢复未确认", "Restore unconfirmed") }
        if let rpm = session.appliedRPM {
            let label = thermal.fanMode == .manual ? L("手动", "Manual") : L("模式未确认", "Mode unconfirmed")
            return label + " · " + formatFanSpeed(Double(rpm))
        }
        guard thermal.fans?.isEmpty == false else { return "" }
        switch thermal.fanMode {
        case .automatic: return L("自动", "Automatic")
        case .manual: return L("手动", "Manual")
        case nil: return L("模式未确认", "Mode unconfirmed")
        }
    }

    private var canRestore: Bool {
        session.canRestore || thermal.fans?.contains { $0.mode == .manual } == true
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "fanblades").foregroundStyle(.blue)
                Text(L("风扇", "Fans")).fontWeight(.semibold)
                Spacer(minLength: 2)
                if !mode.isEmpty {
                    Text(mode)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(canRestore ? Color.orange : .secondary)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                }
            }
            if let fans = thermal.fans, !fans.isEmpty {
                ForEach(fans) { fan in
                    HStack {
                        Text(fans.count == 1 ? L("当前转速", "Current speed") : L("风扇 \(fan.id + 1)", "Fan \(fan.id + 1)"))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(fan.rpm.map(formatFanSpeed) ?? L("读取失败", "Unavailable"))
                    }
                }
            } else {
                Text(thermal.fans == nil ? L("风扇信息不可用", "Fan data unavailable") : L("无风扇机型", "Fanless Mac"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }

            if let range = thermal.controlRange {
                let target = draft ?? session.appliedRPM.map(Double.init)
                let rpm = min(range.upperBound, max(range.lowerBound, target?.rounded() ?? range.lowerBound))
                let title = thermal.fans?.count == 1 ? L("目标转速", "Target speed") : L("共同目标转速", "Shared target")
                let locked = session.pending != nil || session.needsRecovery
                HStack {
                    Text(title).foregroundStyle(.secondary)
                    Spacer()
                    Text(target == nil ? "—" : formatFanSpeed(rpm))
                        .fontWeight(.semibold).foregroundStyle(target == nil ? Color.secondary : .blue)
                }
                Slider(value: Binding(get: { rpm }, set: { draft = $0 }),
                       in: range, step: min(100, range.upperBound - range.lowerBound)) { editing in
                    // The initial thumb is at the minimum. A click there need not change its value.
                    if editing && draft == nil && session.appliedRPM == nil { draft = rpm }
                }
                .accessibilityLabel(title)
                .accessibilityValue(target == nil ? L("未设置", "Not set") : formatFanSpeed(rpm))
                .disabled(locked)
                HStack {
                    restoreButton
                    Spacer()
                    Button(session.appliedRPM == nil ? L("手动应用", "Set manual") : L("应用转速", "Apply")) {
                        session.send(.manual(Int(rpm)))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(locked || target == nil || session.appliedRPM == Int(rpm))
                }
            } else {
                if thermal.fans?.isEmpty == false && !session.needsRecovery {
                    note(L("无法确认全部风扇的读数和共同调速范围。", "Some readings or a shared fan range are unavailable."))
                }
                if canRestore {
                    restoreButton.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let error = session.error {
                note(error).foregroundStyle(.red)
            } else if session.appliedRPM != nil {
                note(L("退出时会尝试恢复系统自动控制。", "On quit, ChipTail will request automatic control."))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12.5))
        .monospacedDigit()
        .panelSection()
    }

    private var restoreButton: some View {
        Button(L("恢复自动", "Restore auto")) {
            session.send(.automatic)
            draft = nil
        }
        .disabled(!canRestore || session.pending == .automatic)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
