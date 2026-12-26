import SwiftUI

struct MonitorView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject private var fanControl = FanControlSession.shared
    @Environment(\.colorScheme) var colorScheme
    @State private var fanTargetRPM: Double = 0

    var body: some View {
        VStack(spacing: 10) {
            // CPU
            card {
                sectionHeader(icon: "cpu", title: "CPU", iconColor: .blue,
                              value: monitor.cpu.total)
                usageBar(value: monitor.cpu.total / 100)
                    .padding(.top, 2)
                HStack {
                    label("System", String(format: "%.1f%%", monitor.cpu.system))
                    Spacer()
                    label("User", String(format: "%.1f%%", monitor.cpu.user))
                    Spacer()
                    label("Cores", "\(monitor.cpu.coreCount)")
                }
                .padding(.top, 6)

                if !monitor.cpu.coreUsages.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(Array(monitor.cpu.coreUsages.enumerated()), id: \.offset) { _, usage in
                            GeometryReader { geo in
                                VStack(spacing: 0) {
                                    Spacer(minLength: 0)
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(gradientForUsage(usage / 100))
                                        .frame(height: max(3, geo.size.height * clamp(usage / 100)))
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(barTrackColor)
                            )
                        }
                    }
                    .frame(height: 20)
                    .padding(.top, 8)
                }
            }

            // Temperature & Fans
            card {
                HStack {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.red)
                    Text("Thermal")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }

                HStack(alignment: .top) {
                    label("System Temp", formatTemperature(monitor.thermal.temperature))
                    Spacer()

                    if !monitor.thermal.fans.isEmpty {
                        ForEach(monitor.thermal.fans) { fan in
                            label(
                                monitor.thermal.fans.count == 1 ? "Fan" : "Fan \(fan.id + 1)",
                                formatFanSpeed(fan.rpm)
                            )
                            if fan.id != monitor.thermal.fans.last?.id {
                                Spacer()
                            }
                        }
                    } else {
                        label("Fan", monitor.thermal.fanCountKnown ? "Fanless" : "Unavailable")
                    }
                }
                .padding(.top, 8)

                if !monitor.thermal.fans.isEmpty {
                    Divider()
                        .padding(.vertical, 10)

                    HStack {
                        Text("Fan Control")
                            .font(.system(size: 11, weight: .semibold))
                        Spacer()
                        Text(fanControl.message ?? "Automatic")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(fanControl.isManual ? .orange : .secondary)
                    }

                    HStack(spacing: 8) {
                        Slider(
                            value: $fanTargetRPM,
                            in: fanControlRange,
                            step: 100
                        )
                        Text(formatFanSpeed(fanTargetRPM))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .frame(width: 72, alignment: .trailing)
                    }
                    .padding(.top, 6)

                    HStack {
                        Button("Automatic") {
                            fanControl.restoreAutomatic()
                        }
                        .disabled(!fanControl.isManual && !fanControl.isWorking)

                        Spacer()

                        Button(fanControl.isManual ? "Apply" : "Manual") {
                            fanControl.setManual(targetRPM: fanTargetRPM)
                        }
                        .disabled(fanControl.isWorking)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 6)

                    Text("Automatic control is restored when the app quits.")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                }
            }

            // Memory
            card {
                sectionHeader(icon: "memorychip", title: "Memory", iconColor: .purple,
                              value: monitor.memory.usedPercentage)
                usageBar(value: monitor.memory.usedPercentage / 100)
                    .padding(.top, 2)
                HStack {
                    label("Used", formatBytes(monitor.memory.used))
                    Spacer()
                    label("Wired", formatBytes(monitor.memory.wired))
                    Spacer()
                    label("Compr", formatBytes(monitor.memory.compressed))
                }
                .padding(.top, 6)
                HStack {
                    label("Free", formatBytes(monitor.memory.free))
                    Spacer()
                    label("Total", formatBytes(monitor.memory.total))
                    Spacer()
                    Color.clear.frame(width: 50)
                }
                .padding(.top, 4)
            }

            // Disk
            ForEach(monitor.disks) { disk in
                card {
                    sectionHeader(icon: "internaldrive", title: disk.name, iconColor: .orange,
                                  value: disk.usedPercentage)
                    usageBar(value: disk.usedPercentage / 100)
                        .padding(.top, 2)
                    HStack {
                        label("Used", formatBytes(disk.used))
                        Spacer()
                        label("Free", formatBytes(disk.free))
                        Spacer()
                        label("Total", formatBytes(disk.total))
                    }
                    .padding(.top, 6)
                }
            }

            // Network
            card {
                HStack {
                    Image(systemName: "network")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.teal)
                    Text("Network")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                HStack(spacing: 20) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.teal)
                        Text(formatSpeed(monitor.network.uploadSpeed))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary.opacity(0.8))
                    }
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.blue)
                        Text(formatSpeed(monitor.network.downloadSpeed))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary.opacity(0.8))
                    }
                    Spacer()
                }
                .padding(.top, 4)
            }

            // Footer
            HStack {
                Image(systemName: "clock")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(formatUptime(monitor.uptime))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: { NSApplication.shared.terminate(nil) }) {
                    Text("Quit")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
        .frame(width: 320)
        .onAppear(perform: initializeFanTarget)
        .onChange(of: monitor.thermal.fans.count) { _, _ in
            initializeFanTarget()
        }
    }

    // MARK: - Card Container

    @ViewBuilder
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(cardStroke, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Components

    private func sectionHeader(icon: String, title: String, iconColor: Color, value: Double) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(iconColor)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer()
            Text(String(format: "%.1f%%", value))
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(colorForUsage(value / 100))
                .contentTransition(.numericText())
        }
    }

    private func usageBar(value: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(barTrackColor)
                Capsule()
                    .fill(gradientForUsage(value))
                    .frame(width: max(0, geo.size.width * clamp(value)))
                    .animation(.easeInOut(duration: 0.5), value: value)
            }
        }
        .frame(height: 8)
    }

    private func label(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Adaptive Style

    private var cardBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.06)
            : Color.black.opacity(0.035)
    }

    private var cardStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
    }

    private var barTrackColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.12)
            : Color.black.opacity(0.1)
    }

    private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

    private var fanControlRange: ClosedRange<Double> {
        let minimum = monitor.thermal.fans.compactMap(\.minimumRPM).max() ?? 1_000
        let maximum = monitor.thermal.fans.compactMap(\.maximumRPM).min() ?? 6_000
        return minimum < maximum ? minimum...maximum : 1_000...6_000
    }

    private func initializeFanTarget() {
        guard fanTargetRPM == 0, let current = monitor.thermal.fans.first?.rpm else { return }
        fanTargetRPM = min(
            fanControlRange.upperBound,
            max(fanControlRange.lowerBound, current)
        )
    }
}
