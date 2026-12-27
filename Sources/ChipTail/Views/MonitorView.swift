import SwiftUI

@Observable
final class PanelState {
    var showsSettings = false
}

struct MonitorView: View {
    @ObservedObject var monitor: SystemMonitor
    @Bindable var panel: PanelState
    @State private var contentHeight: CGFloat = 380

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 13)
                .padding(.top, 10)
                .padding(.bottom, 4)
            NavigationStack {
                dashboard
                    .navigationDestination(isPresented: $panel.showsSettings) {
                        SettingsView(load: monitor.snapshot.cpu.total)
                    }
            }
            .frame(height: min(contentHeight, 480))
            .scrollBounceBehavior(.basedOnSize)
            Divider().padding(.horizontal, 16)
            footer
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(height: 36)
        }
        .monospacedDigit()
        .frame(width: 356)
    }

    private var dashboard: some View {
        let data = monitor.snapshot
        return ScrollView {
            VStack(spacing: 0) {
                CPUView(cpu: data.cpu, history: data.cpuHistory)
                memory(data.memory)
                Divider()
                disks(data.disks)
                Divider()
                network(data.network)
                FanView(thermal: data.thermal)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
            }
            .padding(.horizontal, 16)
            .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: {
                contentHeight = $0
            }
        }
    }

    @ViewBuilder private var header: some View {
        if panel.showsSettings {
            Text(L("设置", "Settings"))
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 26)
                .overlay(alignment: .leading) {
                    panelButton("chevron.backward", L("返回", "Back")) {
                        panel.showsSettings = false
                    }
                    .keyboardShortcut("[", modifiers: .command)
                }
        } else {
            HStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 26, height: 26)
                Text("ChipTail").font(.system(size: 15, weight: .semibold))
                Text("栗动").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "thermometer.medium").foregroundStyle(.orange)
                    Text(monitor.snapshot.thermal.temperature.map { String(format: "%.1f °C", $0) } ?? "—")
                }
                .font(.system(size: 12, weight: .medium))
                .accessibilityElement(children: .combine)
                .help(L("系统温度", "System temperature"))
                Divider().frame(height: 12).padding(.leading, 4)
                panelButton("gearshape", L("设置", "Settings")) {
                    panel.showsSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if panel.showsSettings {
            HStack(spacing: 5) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 22, height: 22)
                Text("ChipTail").fontWeight(.medium)
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    Text("v" + version)
                }
            }
        } else {
            HStack {
                Text(L("已运行 ", "Uptime ") + formatUptime(monitor.snapshot.uptime))
                Spacer()
                panelButton("power", L("退出 ChipTail", "Quit ChipTail")) {
                    NSApp.terminate(nil)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 13)
        }
    }

    private func memory(_ memory: MemoryUsage) -> some View {
        CapacityRow(title: L("内存", "Memory"), icon: "memorychip", used: memory.used,
                    total: memory.total, percent: memory.usedPercentage, color: .blue) {
            HStack {
                Text(L("联动 ", "Wired ") + formatBytes(memory.wired))
                Spacer()
                Text(L("压缩 ", "Compressed ") + formatBytes(memory.compressed))
                Spacer()
                Text(L("空闲 ", "Free ") + formatBytes(memory.free))
            }
        }
    }

    @ViewBuilder private func disks(_ disks: [DiskUsage]) -> some View {
        if let primary = disks.first {
            let title = primary.mountPoint == "/" ? L("系统盘", "System") : L("磁盘", "Disk")
            let extra = disks.count > 1 ? " +\(disks.count - 1)" : ""
            CapacityRow(title: title + extra, icon: "internaldrive", used: primary.used,
                        total: primary.total, percent: primary.usedPercentage, color: .secondary) {
                ForEach(disks) { disk in
                    HStack {
                        Text(disk.name).fontWeight(.medium).foregroundStyle(.primary)
                            .lineLimit(1).truncationMode(.middle)
                            .help(disk.name + " · " + disk.mountPoint)
                        Spacer()
                        Text(String(format: "%.1f%%", disk.usedPercentage)).fixedSize()
                    }
                    HStack {
                        Text(formatBytes(disk.used) + " / " + formatBytes(disk.total))
                        Spacer()
                        Text(L("可用 ", "Available ") + formatBytes(disk.free))
                    }
                    .padding(.bottom, 3)
                }
            }
        } else {
            HStack {
                Label(L("磁盘", "Disk"), systemImage: "internaldrive")
                Spacer()
                Text("—").foregroundStyle(.secondary)
            }
            .frame(height: 36)
        }
    }

    private func network(_ network: NetworkUsage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "network").foregroundStyle(.secondary)
            Text(L("网络", "Network"))
            Spacer()
            Text("↑ " + formatSpeed(network.uploadSpeed))
                .accessibilityLabel(L("上传 ", "Upload ") + formatSpeed(network.uploadSpeed))
            Text("↓ " + formatSpeed(network.downloadSpeed))
                .accessibilityLabel(L("下载 ", "Download ") + formatSpeed(network.downloadSpeed))
        }
        .font(.system(size: 12))
        .frame(height: 36)
        .help(L("累计上传 ", "Total sent ") + formatBytes(network.totalSent)
              + L(" · 累计下载 ", " · Received ") + formatBytes(network.totalReceived))
    }
}
