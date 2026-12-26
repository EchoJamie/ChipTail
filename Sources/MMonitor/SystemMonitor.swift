import Foundation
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
    let id: Int
    var rpm: Double
    var minimumRPM: Double?
    var maximumRPM: Double?
}

struct ThermalUsage {
    var temperature: Double?
    var fans: [FanSpeed] = []
    var fanCountKnown = false
}

// MARK: - System Monitor

class SystemMonitor: ObservableObject {
    @Published var cpu = CPUUsage()
    @Published var memory = MemoryUsage()
    @Published var disks: [DiskUsage] = []
    @Published var network = NetworkUsage()
    @Published var thermal = ThermalUsage()
    @Published var uptime: TimeInterval = 0
    @Published var cpuHistory: [Double] = Array(repeating: 0, count: 60)

    private var timer: Timer?
    private var prevCPUTicksPerCore: [[Int32]]?
    private var prevNetworkBytes: (sent: UInt64, received: UInt64)?
    private var prevTimestamp: Date?
    private let smc = SMCReader()

    init() {
        start()
    }

    func start() {
        guard timer == nil else { return }

        // Take initial snapshots for delta calculations
        snapshotCPU()
        prevNetworkBytes = readNetworkBytes()
        prevTimestamp = Date()

        // First real update after brief delay (to have a delta)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.update()
        }

        // Periodic updates
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.update()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func update() {
        updateCPU()
        updateMemory()
        updateDisks()
        updateNetwork()
        updateThermal()
        uptime = ProcessInfo.processInfo.systemUptime
    }

    // MARK: - CPU

    private func snapshotCPU() {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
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

        var coreTicks: [[Int32]] = []
        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            coreTicks.append([
                info[base + Int(CPU_STATE_USER)],
                info[base + Int(CPU_STATE_SYSTEM)],
                info[base + Int(CPU_STATE_IDLE)],
                info[base + Int(CPU_STATE_NICE)]
            ])
        }
        prevCPUTicksPerCore = coreTicks
        cpu.coreCount = Int(numCPUs)
    }

    private func updateCPU() {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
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

        guard let prev = prevCPUTicksPerCore else {
            snapshotCPU()
            return
        }

        var totalUser: Int64 = 0
        var totalSystem: Int64 = 0
        var totalIdle: Int64 = 0
        var totalNice: Int64 = 0
        var coreUsages: [Double] = []
        var newCoreTicks: [[Int32]] = []

        let coreCount = min(Int(numCPUs), prev.count)
        for i in 0..<coreCount {
            let base = Int(CPU_STATE_MAX) * i
            let curUser = info[base + Int(CPU_STATE_USER)]
            let curSystem = info[base + Int(CPU_STATE_SYSTEM)]
            let curIdle = info[base + Int(CPU_STATE_IDLE)]
            let curNice = info[base + Int(CPU_STATE_NICE)]

            let dUser = Int64(curUser) - Int64(prev[i][0])
            let dSystem = Int64(curSystem) - Int64(prev[i][1])
            let dIdle = Int64(curIdle) - Int64(prev[i][2])
            let dNice = Int64(curNice) - Int64(prev[i][3])

            totalUser += dUser
            totalSystem += dSystem
            totalIdle += dIdle
            totalNice += dNice

            let coreTotal = dUser + dSystem + dIdle + dNice
            let usage = coreTotal > 0 ? Double(dUser + dSystem) / Double(coreTotal) * 100.0 : 0.0
            coreUsages.append(max(0, min(100, usage)))
            newCoreTicks.append([curUser, curSystem, curIdle, curNice])
        }

        // Handle new cores appearing
        for i in coreCount..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            newCoreTicks.append([
                info[base + Int(CPU_STATE_USER)],
                info[base + Int(CPU_STATE_SYSTEM)],
                info[base + Int(CPU_STATE_IDLE)],
                info[base + Int(CPU_STATE_NICE)]
            ])
            coreUsages.append(0)
        }

        prevCPUTicksPerCore = newCoreTicks

        let totalTicks = totalUser + totalSystem + totalIdle + totalNice
        if totalTicks > 0 {
            cpu.user = Double(totalUser) / Double(totalTicks) * 100.0
            cpu.system = Double(totalSystem) / Double(totalTicks) * 100.0
            cpu.idle = Double(totalIdle) / Double(totalTicks) * 100.0
            cpu.nice = Double(totalNice) / Double(totalTicks) * 100.0
        }
        cpu.coreCount = Int(numCPUs)
        cpu.coreUsages = coreUsages

        cpuHistory.append(cpu.total)
        if cpuHistory.count > 60 {
            cpuHistory.removeFirst()
        }
    }

    // MARK: - Memory

    private func updateMemory() {
        var size = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        var stats = vm_statistics64_data_t()

        let result: kern_return_t = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &size)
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

        memory = MemoryUsage(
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

        disks = result
    }

    // MARK: - Network

    private func readNetworkBytes() -> (sent: UInt64, received: UInt64) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var len: Int = 0

        guard sysctl(&mib, UInt32(mib.count), nil, &len, nil, 0) == 0, len > 0 else {
            return (0, 0)
        }

        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, UInt32(mib.count), &buf, &len, nil, 0) == 0 else {
            return (0, 0)
        }

        var totalSent: UInt64 = 0
        var totalReceived: UInt64 = 0
        var offset = 0

        while offset < len {
            let msgPtr = buf.withUnsafeMutableBufferPointer { ptr -> if_msghdr in
                ptr.baseAddress!.advanced(by: offset)
                    .withMemoryRebound(to: if_msghdr.self, capacity: 1) { $0.pointee }
            }

            if msgPtr.ifm_msglen == 0 { break }

            if Int32(msgPtr.ifm_type) == RTM_IFINFO2 {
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
        let current = readNetworkBytes()
        let now = Date()

        if let prev = prevNetworkBytes, let prevTime = prevTimestamp {
            let timeDelta = now.timeIntervalSince(prevTime)
            if timeDelta > 0 {
                let sentDelta = current.sent >= prev.sent ? current.sent - prev.sent : 0
                let recvDelta = current.received >= prev.received ? current.received - prev.received : 0
                network.uploadSpeed = Double(sentDelta) / timeDelta
                network.downloadSpeed = Double(recvDelta) / timeDelta
            }
        }

        network.totalSent = current.sent
        network.totalReceived = current.received
        prevNetworkBytes = current
        prevTimestamp = now
    }

    // MARK: - Temperature & Fans

    private func updateThermal() {
        guard let smc else {
            thermal = ThermalUsage()
            return
        }

        let speeds = smc.fanSpeeds()
        thermal = ThermalUsage(
            temperature: smc.systemTemperature(),
            fans: speeds?.enumerated().map {
                let range = smc.fanRange(at: $0.offset)
                return FanSpeed(
                    id: $0.offset,
                    rpm: $0.element,
                    minimumRPM: range?.lowerBound,
                    maximumRPM: range?.upperBound
                )
            } ?? [],
            fanCountKnown: speeds != nil
        )
    }
}
