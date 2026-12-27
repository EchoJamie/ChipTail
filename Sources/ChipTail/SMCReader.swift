import Foundation
import IOKit

/// Minimal Apple SMC client used for temperature and fan sensors/control.
final class SMCReader {
    private let connection: io_connect_t
    private var temperatureKeys: [String]?
    private var testModeEnabled = false

    init?() {
        guard MemoryLayout<SMCKeyData>.stride == 80 else { return nil }

        let serviceNames = ["AppleSMC", "AppleSMCKeysEndpoint"]
        let service = serviceNames.lazy
            .map { IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching($0)) }
            .first { $0 != 0 } ?? 0
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else {
            return nil
        }
        self.connection = connection
    }

    deinit {
        IOServiceClose(connection)
    }

    /// Sensor names that older Intel and Apple silicon models used. Apple
    /// renames these between chip generations, so this is only a fast path.
    private static let knownTemperatureKeys = [
        // Intel CPU sensors
        "TC0P", "TC0D", "TC0E", "TC0F",
        // Apple silicon performance/efficiency core sensors
        "Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0P",
        "Te05", "Te0L",
        // Apple silicon GPU/SoC sensors
        "Tg05", "Tg0D", "Ts0S"
    ]

    /// Sensor families that track SoC temperature, most processor-specific
    /// first. Measured on an M5 Pro under load, `Tm*` is the CPU core group and
    /// climbs ~16 °C where the GPU, board and uncore rails move only a few
    /// degrees, so taking the widest set would report a board sensor instead.
    private static let temperatureFamilies = ["Tm", "Tp", "Te", "Tg", "Ts", "TC"]

    /// Returns the hottest available processor sensor.
    func systemTemperature() -> Double? {
        if temperatureKeys == nil {
            temperatureKeys = discoverTemperatureKeys()
        }

        return temperatureKeys?
            .compactMap { validTemperature(readNumber(for: $0)) }
            .max()
    }

    /// Uses the known key names when they answer on this model, otherwise scans
    /// the SMC key table and keeps the most processor-specific family present.
    private func discoverTemperatureKeys() -> [String] {
        let known = Self.knownTemperatureKeys
            .filter { validTemperature(readNumber(for: $0)) != nil }
        if !known.isEmpty { return known }

        let keys = allKeys()
        for family in Self.temperatureFamilies {
            let matches = keys.filter { key in
                guard key.hasPrefix(family) else { return false }
                return validTemperature(readNumber(for: key)) != nil
            }
            if !matches.isEmpty { return matches }
        }

        return []
    }

    /// Enumerates every four-character key in the SMC key table.
    private func allKeys() -> [String] {
        var keys: [String] = []

        for index in 0..<10_000 {
            var input = SMCKeyData()
            var output = SMCKeyData()
            input.data8 = 8 // get key from index
            input.data32 = UInt32(index)
            guard call(input: &input, output: &output) else { break }

            let key = fourCharacterString(output.key)
            // Guard against a NUL-filled reply should the table end without an
            // error, which would otherwise loop until the bound.
            guard key.utf8.count == 4, key.utf8.allSatisfy({ $0 >= 0x20 && $0 < 0x7f }) else { break }
            keys.append(key)
        }

        return keys
    }

    func fans() -> [FanSpeed]? {
        guard let count = fanCount() else { return nil }
        return (0..<count).map { index in
            let speed = readNumber(for: "F\(index)Ac").flatMap { (0..<20_000).contains($0) ? $0 : nil }
            return FanSpeed(id: index, rpm: speed, range: fanRange(at: index), mode: fanMode(at: index))
        }
    }

    private func fanMode(at index: Int) -> FanSpeed.Mode? {
        let value = readNumber(for: "F\(index)Md") ?? readNumber(for: "F\(index)md")
        return value.flatMap(FanSpeed.Mode.init(rawValue:))
    }

    private func fanRange(at index: Int) -> ClosedRange<Double>? {
        guard let minimum = readNumber(for: "F\(index)Mn"),
              let maximum = readNumber(for: "F\(index)Mx"),
              minimum >= 0, maximum > minimum, maximum < 20_000
        else { return nil }
        return minimum...maximum
    }

    /// Sets every fan to a manual target. Must be called by a root process.
    /// Returns an error message, or nil on success.
    func setManualFans(targetRPM: Double) -> String? {
        guard geteuid() == 0 else { return L("需要管理员权限", "Administrator privileges are required") }
        guard let fans = fans(), ThermalUsage(fans: fans).controlRange?.contains(targetRPM) == true else {
            return L("风扇读数不可用或目标超出范围", "Fan readings unavailable or target out of range")
        }
        let count = fans.count

        if !setFanModes(count: count, mode: .manual) {
            // M3/M4 thermal management can hold mode 3 until Ftst is enabled.
            guard writeNumber(1, for: "Ftst") else {
                return L("系统未释放风扇控制权", "The system thermal manager did not release fan control")
            }

            testModeEnabled = true
            var changed = false
            for _ in 0..<50 {
                if setFanModes(count: count, mode: .manual) {
                    changed = true
                    break
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            guard changed else {
                return L("无法切换为手动模式", "Unable to switch the fans to manual mode")
            }
        }

        for index in 0..<count {
            let key = "F\(String(index, radix: 16, uppercase: true))Tg"
            guard writeNumber(targetRPM, for: key) else {
                return L("无法设置风扇 \(index + 1) 的转速", "Unable to set fan \(index + 1) speed")
            }
        }
        return nil
    }

    /// Restores firmware-controlled fan operation. Must be called by root.
    @discardableResult
    func setAutomaticFans() -> String? {
        guard geteuid() == 0 else { return L("需要管理员权限", "Administrator privileges are required") }
        guard let count = fanCount(), count > 0 else { return L("未找到可控风扇", "No controllable fan was found") }

        let restored = setFanModes(count: count, mode: .automatic)
        let released = writeNumber(0, for: "Ftst")
        if testModeEnabled && !released { return L("无法释放风扇控制", "Unable to release fan control") }
        testModeEnabled = false
        // A fan still reporting manual mode must trigger the worker's recovery attempt.
        guard restored, !(0..<count).contains(where: { fanMode(at: $0) == .manual }) else {
            return L("无法恢复自动控制", "Unable to restore automatic fan control")
        }
        return nil
    }

    private func fanCount() -> Int? {
        guard let count = readNumber(for: "FNum") else { return nil }
        return (0...8).contains(count) ? Int(exactly: count) : nil
    }

    private func setFanModes(count: Int, mode: FanSpeed.Mode) -> Bool {
        var succeeded = true
        for index in 0..<count {
            let prefix = "F\(index)"
            if !writeNumber(mode.rawValue, for: prefix + "Md") &&
                !writeNumber(mode.rawValue, for: prefix + "md") {
                if mode == .manual { return false }
                succeeded = false
            }
        }
        return succeeded
    }

    private func validTemperature(_ value: Double?) -> Double? {
        guard let value, value > -20, value < 125 else { return nil }
        return value
    }

    private func readNumber(for key: String) -> Double? {
        guard let value = readValue(for: key) else { return nil }

        switch value.type {
        case "sp78":
            guard value.bytes.count >= 2 else { return nil }
            let raw = UInt16(value.bytes[0]) << 8 | UInt16(value.bytes[1])
            return Double(Int16(bitPattern: raw)) / 256.0
        case "fpe2":
            guard value.bytes.count >= 2 else { return nil }
            let raw = UInt16(value.bytes[0]) << 8 | UInt16(value.bytes[1])
            return Double(raw) / 4.0
        case "flt ":
            guard value.bytes.count >= 4 else { return nil }
            let raw = UInt32(value.bytes[0])
                | UInt32(value.bytes[1]) << 8
                | UInt32(value.bytes[2]) << 16
                | UInt32(value.bytes[3]) << 24
            return Double(Float(bitPattern: raw))
        case "ui8 ":
            return value.bytes.first.map(Double.init)
        case "ui16":
            guard value.bytes.count >= 2 else { return nil }
            return Double(UInt16(value.bytes[0]) << 8 | UInt16(value.bytes[1]))
        case "ui32":
            guard value.bytes.count >= 4 else { return nil }
            return Double(
                UInt32(value.bytes[0]) << 24
                    | UInt32(value.bytes[1]) << 16
                    | UInt32(value.bytes[2]) << 8
                    | UInt32(value.bytes[3])
            )
        default:
            return nil
        }
    }

    private func readValue(for key: String) -> (type: String, bytes: [UInt8])? {
        guard let keyCode = fourCharacterCode(key) else { return nil }

        guard let info = keyInfo(for: keyCode) else { return nil }
        let dataSize = Int(info.dataSize)
        guard dataSize > 0, dataSize <= 32 else { return nil }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = keyCode
        input.keyInfo.dataSize = info.dataSize
        input.data8 = 5 // read key bytes
        guard call(input: &input, output: &output) else { return nil }

        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(dataSize)) }
        let type = fourCharacterString(info.dataType)
        return (type, bytes)
    }

    private func keyInfo(for keyCode: UInt32) -> SMCKeyInfo? {
        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = keyCode
        input.data8 = 9
        guard call(input: &input, output: &output) else { return nil }
        return output.keyInfo
    }

    private func writeNumber(_ value: Double, for key: String) -> Bool {
        guard let keyCode = fourCharacterCode(key),
              let info = keyInfo(for: keyCode),
              let bytes = encodedNumber(value, type: fourCharacterString(info.dataType)),
              bytes.count == Int(info.dataSize),
              bytes.count <= 32
        else { return false }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = keyCode
        input.keyInfo.dataSize = info.dataSize
        input.data8 = 6 // write key bytes
        withUnsafeMutableBytes(of: &input.bytes) { destination in
            destination.copyBytes(from: bytes)
        }
        return call(input: &input, output: &output)
    }

    private func encodedNumber(_ value: Double, type: String) -> [UInt8]? {
        switch type {
        case "flt ":
            let raw = Float(value).bitPattern
            return [
                UInt8(raw & 0xff),
                UInt8((raw >> 8) & 0xff),
                UInt8((raw >> 16) & 0xff),
                UInt8((raw >> 24) & 0xff)
            ]
        case "fpe2":
            let raw = UInt16(max(0, min(Double(UInt16.max), value * 4)).rounded())
            return [UInt8((raw >> 8) & 0xff), UInt8(raw & 0xff)]
        case "ui8 ":
            return [UInt8(max(0, min(255, value)).rounded())]
        case "ui16":
            let raw = UInt16(max(0, min(Double(UInt16.max), value)).rounded())
            return [UInt8((raw >> 8) & 0xff), UInt8(raw & 0xff)]
        default:
            return nil
        }
    }

    private func call(input: inout SMCKeyData, output: inout SMCKeyData) -> Bool {
        var outputSize = MemoryLayout<SMCKeyData>.stride
        let result = IOConnectCallStructMethod(
            connection,
            2,
            &input,
            MemoryLayout<SMCKeyData>.stride,
            &output,
            &outputSize
        )
        return result == KERN_SUCCESS && output.result == 0
    }

    private func fourCharacterCode(_ string: String) -> UInt32? {
        let bytes = Array(string.utf8)
        guard bytes.count == 4 else { return nil }
        return bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private func fourCharacterString(_ code: UInt32) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xff),
            UInt8((code >> 16) & 0xff),
            UInt8((code >> 8) & 0xff),
            UInt8(code & 0xff)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}

private struct SMCKeyDataVersion {
    var major: UInt8 = 0
    var minor: UInt8 = 0
    var build: UInt8 = 0
    var reserved: UInt8 = 0
    var release: UInt16 = 0
}

private struct SMCKeyDataLimit {
    var version: UInt16 = 0
    var length: UInt16 = 0
    var cpuLimit: UInt32 = 0
    var gpuLimit: UInt32 = 0
    var memoryLimit: UInt32 = 0
}

private struct SMCKeyInfo {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var dataAttributes: UInt8 = 0
}

private struct SMCKeyData {
    var key: UInt32 = 0
    var version = SMCKeyDataVersion()
    var limit = SMCKeyDataLimit()
    var keyInfo = SMCKeyInfo()
    // Swift reuses a nested struct's trailing padding. Keep the following
    // fields at the offsets required by the kernel's 80-byte C structure.
    var keyInfoPadding: (UInt8, UInt8, UInt8) = (0, 0, 0)
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    ) = (
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0
    )
}
