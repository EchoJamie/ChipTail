import AppKit
import Darwin
import Foundation

final class FanControlSession: ObservableObject {
    static let shared = FanControlSession()

    enum Request: Equatable {
        case manual(Int)
        case automatic

        var command: String {
            switch self {
            case .manual(let rpm): return String(rpm)
            case .automatic: return "auto"
            }
        }
    }

    @Published private(set) var appliedRPM: Int?
    @Published private(set) var pending: Request?
    @Published private(set) var error: String?
    @Published private(set) var needsRecovery = false

    private var directory: URL?
    private var authorizationProcess: Process?
    private var pollTimer: Timer?
    private var onQuitFailure: (() -> Void)?

    private init() {}

    var canRestore: Bool { appliedRPM != nil || needsRecovery || pending != nil }

    func send(_ request: Request) {
        guard pending != request else { return }
        if case .manual(let rpm) = request {
            guard pending == nil, !needsRecovery, (0..<20_000).contains(rpm) else { return }
        }
        do {
            if let directory {
                try request.command.write(to: directory.appendingPathComponent("command"),
                                          atomically: true, encoding: .utf8)
            } else {
                let dir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("chiptail-fan-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                        attributes: [.posixPermissions: 0o700])
                directory = dir
                let command = dir.appendingPathComponent("command")
                try request.command.write(to: command, atomically: true, encoding: .utf8)
                try launchAuthorizedWorker(commandURL: command, statusURL: dir.appendingPathComponent("status"))
            }
            pending = request
            error = nil
            if case .manual = request {
                pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
                    guard let self, case .manual(let rpm) = self.pending else {
                        timer.invalidate()
                        return
                    }
                    // Ignore the previous acknowledgement while applying a new target.
                    if self.status == "active:\(rpm)" {
                        self.appliedRPM = rpm
                        self.pending = nil
                        timer.invalidate()
                    }
                }
            }
        } catch {
            if authorizationProcess == nil { cleanupSession() }
            if request == .automatic { needsRecovery = true }
            self.error = error.localizedDescription
        }
    }

    func prepareToQuit(onFailure: @escaping () -> Void) -> NSApplication.TerminateReply {
        if needsRecovery && pending != .automatic {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L("尚未确认风扇已恢复自动控制", "Automatic fan control is unconfirmed")
            alert.informativeText = error ?? ""
            alert.addButton(withTitle: L("返回风扇控制", "Back to Fan Control"))
            alert.addButton(withTitle: L("仍要退出", "Quit Anyway"))
            if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
            DispatchQueue.main.async(execute: onFailure)
            return .terminateCancel
        }
        guard authorizationProcess != nil else { return .terminateNow }
        send(.automatic)
        guard pending == .automatic else {
            DispatchQueue.main.async(execute: onFailure)
            return .terminateCancel
        }
        onQuitFailure = onFailure
        return .terminateLater
    }

    private var status: String? {
        guard let directory else { return nil }
        return try? String(contentsOf: directory.appendingPathComponent("status"), encoding: .utf8)
    }

    private func finish(_ processError: String?) {
        let last = status
        if last == "stopped" || last?.hasPrefix("error:") == true {
            needsRecovery = false
            error = last == "stopped" ? nil : last.map { String($0.dropFirst(6)) }
        } else if last?.hasPrefix("recovery:") == true {
            needsRecovery = true
            error = last.map { String($0.dropFirst(9)) }
        } else {
            needsRecovery = needsRecovery || last != nil || appliedRPM != nil
            error = processError ?? L("风扇控制意外结束", "Fan control ended unexpectedly")
        }
        appliedRPM = nil
        pending = nil
        authorizationProcess = nil
        cleanupSession()
        if let onFailure = onQuitFailure {
            onQuitFailure = nil
            NSApp.reply(toApplicationShouldTerminate: !needsRecovery)
            if needsRecovery { onFailure() }
        }
    }

    private func launchAuthorizedWorker(commandURL: URL, statusURL: URL) throws {
        guard let executable = Bundle.main.executableURL?.path else {
            throw FanControlError.missingExecutable
        }

        let command = [
            shellQuote(executable),
            "--fan-session",
            shellQuote(commandURL.path),
            shellQuote(statusURL.path),
            String(getpid()),
            "-language", (Preferences.shared.language.isChinese ? AppLanguage.chinese : .english).rawValue
        ].joined(separator: " ")
        let appleScriptCommand = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let process = Process()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e",
            "do shell script \"\(appleScriptCommand)\" with administrator privileges"
        ]
        process.standardError = errorPipe
        process.terminationHandler = { [weak self] process in
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorText = String(data: errorData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                self?.finish(errorText?.isEmpty == false ? errorText : nil)
            }
        }
        try process.run()
        authorizationProcess = process
    }

    private func cleanupSession() {
        pollTimer?.invalidate()
        pollTimer = nil
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum FanControlWorker {
    static func runIfRequested() -> Never? {
        let arguments = CommandLine.arguments
        guard arguments.dropFirst().first == "--fan-session" else { return nil }
        guard arguments.count == 7, arguments[5] == "-language", geteuid() == 0,
              let pid = Int32(arguments[4]), pid > 1,
              validateSessionPaths(command: arguments[2], status: arguments[3]) else { exit(2) }

        let command = URL(fileURLWithPath: arguments[2])
        let status = URL(fileURLWithPath: arguments[3])
        guard writeStatus("starting", to: status) else { exit(1) }
        guard let smc = SMCReader() else {
            writeStatus("recovery:" + L("无法连接 SMC", "Unable to open the SMC service"), to: status)
            exit(1)
        }
        let result = run(commandURL: command, statusURL: status, clientPID: pid,
                         apply: smc.setManualFans, restore: smc.setAutomaticFans)
        writeStatus(result, to: status)
        exit(result == "stopped" ? 0 : 1)
    }

    static func run(commandURL: URL, statusURL: URL, clientPID: Int32,
                    apply: (Double) -> String?, restore: () -> String?) -> String {
        var lastTarget: Int?
        var failure: String?
        while kill(clientPID, 0) == 0 {
            guard let command = try? String(contentsOf: commandURL, encoding: .utf8) else {
                failure = L("无法读取风扇指令", "Unable to read fan command")
                break
            }
            if command == "auto" { break }
            guard let target = Int(command), (0..<20_000).contains(target) else {
                failure = L("转速无效", "Invalid fan speed")
                break
            }
            if target != lastTarget {
                failure = apply(Double(target))
                if failure != nil { break }
                lastTarget = target
                guard writeStatus("active:\(target)", to: statusURL) else {
                    failure = L("无法确认控制状态", "Unable to acknowledge fan mode")
                    break
                }
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        if restore() != nil {
            Thread.sleep(forTimeInterval: 0.1)
            if let error = restore() { return "recovery:" + error }
        }
        return failure.map { "error:" + $0 } ?? "stopped"
    }

    private static func validateSessionPaths(command: String, status: String) -> Bool {
        let commandURL = URL(fileURLWithPath: command).standardizedFileURL
        let statusURL = URL(fileURLWithPath: status).standardizedFileURL
        let directory = commandURL.deletingLastPathComponent()
        let isTemporaryPath = commandURL.path.hasPrefix("/private/var/folders/")
            || commandURL.path.hasPrefix("/var/folders/")
            || commandURL.path.hasPrefix("/private/tmp/")
            || commandURL.path.hasPrefix("/tmp/")
        return commandURL.lastPathComponent == "command"
            && statusURL.lastPathComponent == "status"
            && statusURL.deletingLastPathComponent() == directory
            && directory.lastPathComponent.hasPrefix("chiptail-fan-")
            && isTemporaryPath
    }

    @discardableResult
    private static func writeStatus(_ status: String, to url: URL) -> Bool {
        (try? status.write(to: url, atomically: true, encoding: .utf8)) != nil
    }
}

private enum FanControlError: LocalizedError {
    case missingExecutable

    var errorDescription: String? {
        L("找不到风扇控制程序", "Unable to locate the fan control executable")
    }
}
