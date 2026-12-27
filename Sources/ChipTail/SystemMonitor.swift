import Foundation
import Combine
import Darwin

// MARK: - Data Models

struct CPUUsage {
    var system: Double = 0
    var user: Double = 0
    var idle: Double = 0
    var nice: Double = 0
    var total: Double { system + user + nice }
    var coreCount: Int = 0
    var coreUsages: [Double] = []
}

struct CPUSample {
    static let window: TimeInterval = 120
    let time: TimeInterval
    let usage: Double

    func position(endingAt end: TimeInterval) -> Double {
        1 - (end - time) / Self.window
    }
}

struct MemoryUsage {
    var total: UInt64 = 0
    var used: UInt64 = 0
    var active: UInt64 = 0
    var inactive: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var free: UInt64 = 0
    var appMemory: UInt64 = 0

    var usedPercentage: Double {
        guard total > 0 else { return 0 }
        return Double(used) / Double(total) * 100
    }
}

struct DiskUsage: Identifiable {
    var id: String { mountPoint }
    var name: String = "Macintosh HD"
    var mountPoint: String = "/"
    var total: UInt64 = 0
    var used: UInt64 = 0
    var free: UInt64 = 0

    var usedPercentage: Double {
        guard total > 0 else { return 0 }
        return Double(used) / Double(total) * 100
    }
}

struct NetworkUsage {
    var uploadSpeed: Double = 0
    var downloadSpeed: Double = 0
    var totalSent: UInt64 = 0
    var totalReceived: UInt64 = 0
}

struct FanSpeed: Identifiable {
    enum Mode: Double { case automatic = 0, manual = 1 }

    let id: Int
    let rpm: Double?
    let range: ClosedRange<Double>?
    var mode: Mode?
}

struct ThermalUsage {
    var temperature: Double?
    // nil = count unavailable, [] = confirmed fanless. Never renumber missing sensors.
    var fans: [FanSpeed]?

    var fanMode: FanSpeed.Mode? {
        guard let fans, let mode = fans.first?.mode,
              fans.allSatisfy({ $0.mode == mode }) else { return nil }
        return mode
    }

    var controlRange: ClosedRange<Double>? {
        guard let fans, !fans.isEmpty else { return nil }
        var low = 0.0, high = Double.infinity
        for fan in fans {
            guard fan.rpm != nil, let range = fan.range else { return nil }
            low = max(low, ceil(range.lowerBound))
            high = min(high, floor(range.upperBound))
        }
        return low < high ? low...high : nil
    }
}

struct SystemSnapshot {
    var cpu = CPUUsage()
    var cpuHistory: [CPUSample] = []
    var memory = MemoryUsage()
    var disks: [DiskUsage] = []
    var network = NetworkUsage()
    var thermal = ThermalUsage()
    var uptime: TimeInterval = 0
}

final class SystemMonitor: ObservableObject {
    @Published private(set) var snapshot = SystemSnapshot()
    private let sampler = Sampler()
    private let queue = DispatchQueue(label: "ChipTail.sampling", qos: .utility)
    private var timer: DispatchSourceTimer?

    func start() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(75))
        source.setEventHandler { [weak self] in
            guard let self else { return }
            self.publish(self.sampler.sample())
        }
        timer = source
        source.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        queue.async { self.sampler.reset() }
    }

    func showDetails(_ visible: Bool) {
        queue.async {
            self.sampler.visible = visible
            if visible { self.publish(self.sampler.details(refreshDisks: true)) }
        }
    }

    func volumesChanged() {
        queue.async {
            if self.sampler.visible { self.publish(self.sampler.details(refreshDisks: true)) }
        }
    }

    private func publish(_ value: SystemSnapshot) {
        DispatchQueue.main.async { self.snapshot = value }
    }
}

// All baselines and the IOKit connection belong to the serial sampling queue.
private final class Sampler {
    var visible = false
    private let host = mach_host_self()
    private var value = SystemSnapshot()
    private var prevCPUTicksPerCore: [[Int32]]?
    private var prevNetwork: (sent: UInt64, received: UInt64, time: TimeInterval)?
    private var smc: SMCReader?
    private var tick = 0

    deinit {
        mach_port_deallocate(mach_task_self_, host)
    }

    func reset() {
        prevCPUTicksPerCore = nil
        prevNetwork = nil
        value = SystemSnapshot()
        smc = nil
        tick = 0
    }

    func sample() -> SystemSnapshot {
        value.uptime = ProcessInfo.processInfo.systemUptime
        updateCPU()
        updateMemory()
        updateNetwork()
        defer { tick += 1 }
        if visible && tick.isMultiple(of: 2) {
            return details(refreshDisks: tick.isMultiple(of: 30))
        }
        return value
    }

    func details(refreshDisks: Bool) -> SystemSnapshot {
        if refreshDisks { updateDisks() }
        if smc == nil { smc = SMCReader() }
        value.thermal = ThermalUsage(temperature: smc?.systemTemperature(), fans: smc?.fans())
        return value
    }

    private func updateCPU() {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            host,
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else { return }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(Int(numCPUInfo) * MemoryLayout<Int32>.size)
            )
        }

        let count = Int(numCPUs)
        let ticks = (0..<count).map { i in
            let base = Int(CPU_STATE_MAX) * i
            return [CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE].map {
                info[base + Int($0)]
            }
        }
        defer { prevCPUTicksPerCore = ticks }
        guard let prev = prevCPUTicksPerCore, prev.count == count else { return }

        var totals = [Double](repeating: 0, count: 4)
        let cores = zip(ticks, prev).map { current, last -> Double in
            let delta = zip(current, last).map { Double(UInt32(bitPattern: $0 &- $1)) }
            for i in totals.indices { totals[i] += delta[i] }
            let sum = delta.reduce(0, +)
            return sum > 0 ? 100 * (sum - delta[2]) / sum : 0
        }
        let sum = totals.reduce(0, +)
        guard sum > 0 else { return }
        value.cpu = CPUUsage(system: totals[1] * 100 / sum, user: totals[0] * 100 / sum,
                             idle: totals[2] * 100 / sum, nice: totals[3] * 100 / sum,
                             coreCount: count, coreUsages: cores)
        let cutoff = value.uptime - CPUSample.window
        value.cpuHistory.removeAll { $0.time < cutoff }
        value.cpuHistory.append(CPUSample(time: value.uptime, usage: value.cpu.total))
    }

    // MARK: - Memory

    private func updateMemory() {
        var size = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        var stats = vm_statistics64_data_t()

        let result: kern_return_t = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &size)
            }
        }

        guard result == KERN_SUCCESS else { return }

        let pageSize = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory

        let active = UInt64(stats.active_count) * pageSize
        let inactive = UInt64(stats.inactive_count) * pageSize
        let wired = UInt64(stats.wire_count) * pageSize
        let compressed = UInt64(stats.compressor_page_count) * pageSize
        let free = UInt64(stats.free_count) * pageSize
        let appMemory: UInt64
        if stats.internal_page_count > stats.purgeable_count {
            appMemory = UInt64(stats.internal_page_count - stats.purgeable_count) * pageSize
        } else {
            appMemory = 0
        }
        let used = active + wired + compressed

        value.memory = MemoryUsage(
            total: total,
            used: used,
            active: active,
            inactive: inactive,
            wired: wired,
            compressed: compressed,
            free: free,
            appMemory: appMemory
        )
    }

    // MARK: - Disk

    private func updateDisks() {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsLocalKey
        ]

        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: [.skipHiddenVolumes]
        ) else { return }

        var result: [DiskUsage] = []
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: keys),
                  let isLocal = values.volumeIsLocal, isLocal,
                  let totalCap = values.volumeTotalCapacity,
                  totalCap > 0
            else { continue }

            let total = UInt64(totalCap)
            let available = UInt64(values.volumeAvailableCapacityForImportantUsage ?? 0)
            let used = total > available ? total - available : 0

            result.append(DiskUsage(
                name: values.volumeName ?? url.lastPathComponent,
                mountPoint: url.path,
                total: total,
                used: used,
                free: available
            ))
        }

        value.disks = result.sorted { $0.mountPoint < $1.mountPoint }
    }

    // MARK: - Network

    private func readNetworkBytes() -> (sent: UInt64, received: UInt64)? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len: Int = 0

        guard sysctl(&mib, UInt32(mib.count), nil, &len, nil, 0) == 0, len > 0 else {
            return nil
        }

        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, UInt32(mib.count), &buf, &len, nil, 0) == 0 else {
            return nil
        }

        var totalSent: UInt64 = 0
        var totalReceived: UInt64 = 0
        var offset = 0

        while offset + MemoryLayout<if_msghdr>.size <= len {
            let msgPtr = buf.withUnsafeMutableBufferPointer { ptr -> if_msghdr in
                ptr.baseAddress!.advanced(by: offset)
                    .withMemoryRebound(to: if_msghdr.self, capacity: 1) { $0.pointee }
            }

            guard msgPtr.ifm_msglen > 0, offset + Int(msgPtr.ifm_msglen) <= len else { break }

            if Int32(msgPtr.ifm_type) == RTM_IFINFO2, Int(msgPtr.ifm_msglen) >= MemoryLayout<if_msghdr2>.size {
                let msg2 = buf.withUnsafeMutableBufferPointer { ptr -> if_msghdr2 in
                    ptr.baseAddress!.advanced(by: offset)
                        .withMemoryRebound(to: if_msghdr2.self, capacity: 1) { $0.pointee }
                }
                totalSent += UInt64(msg2.ifm_data.ifi_obytes)
                totalReceived += UInt64(msg2.ifm_data.ifi_ibytes)
            }

            offset += Int(msgPtr.ifm_msglen)
        }

        return (totalSent, totalReceived)
    }

    private func updateNetwork() {
        guard let current = readNetworkBytes() else { return }
        if let prev = prevNetwork {
            let timeDelta = value.uptime - prev.time
            if timeDelta > 0 {
                let sentDelta = current.sent >= prev.sent ? current.sent - prev.sent : 0
                let recvDelta = current.received >= prev.received ? current.received - prev.received : 0
                value.network.uploadSpeed = Double(sentDelta) / timeDelta
                value.network.downloadSpeed = Double(recvDelta) / timeDelta
            }
        }

        value.network.totalSent = current.sent
        value.network.totalReceived = current.received
        prevNetwork = (current.sent, current.received, value.uptime)
    }
}
