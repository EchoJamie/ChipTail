import AppKit
import Darwin
import Foundation

final class FanControlSession: ObservableObject {
    static let shared = FanControlSession()

    @Published private(set) var isManual = false
    @Published private(set) var isWorking = false
    @Published private(set) var message: String?
    @Published private(set) var targetRPM: Double = 0

    private var sessionDirectory: URL?
    private var commandURL: URL?
    private var statusURL: URL?
    private var authorizationProcess: Process?
    private var pollTimer: Timer?

    private init() {}

    func setManual(targetRPM: Double) {
        let target = targetRPM.rounded()
        self.targetRPM = target

        if isManual, let commandURL {
            writeCommand(String(Int(target)), to: commandURL)
            message = "Applying…"
            isWorking = true
            return
        }

        guard authorizationProcess == nil else { return }

        do {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("mmonitor-fan-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o700]
            )
            let commandURL = directory.appendingPathComponent("command")
            let statusURL = directory.appendingPathComponent("status")
            try String(Int(target)).write(to: commandURL, atomically: true, encoding: .utf8)
            try "starting".write(to: statusURL, atomically: true, encoding: .utf8)

            self.sessionDirectory = directory
            self.commandURL = commandURL
            self.statusURL = statusURL
            try launchAuthorizedWorker(
                target: Int(target),
                commandURL: commandURL,
                statusURL: statusURL
            )
            isWorking = true
            message = "Waiting for administrator authorization…"
            startPollingStatus()
        } catch {
            cleanupSession()
            isWorking = false
            message = error.localizedDescription
        }
    }

    func restoreAutomatic() {
        guard let commandURL else {
            isManual = false
            isWorking = false
            message = "Automatic"
            return
        }
        writeCommand("auto", to: commandURL)
        isWorking = true
        message = "Restoring automatic control…"
    }

    func shutdown() {
        if let commandURL {
            writeCommand("auto", to: commandURL)
        }
    }

    private func launchAuthorizedWorker(
        target: Int,
        commandURL: URL,
        statusURL: URL
    ) throws {
        guard let executable = Bundle.main.executableURL?.path else {
            throw FanControlError.missingExecutable
        }

        let command = [
            shellQuote(executable),
            "--fan-session",
            String(target),
            shellQuote(commandURL.path),
            shellQuote(statusURL.path),
            String(getpid())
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
                guard let self else { return }
                self.readStatus()
                if process.terminationStatus != 0, self.commandURL != nil {
                    self.cleanupSession()
                    self.isWorking = false
                    self.isManual = false
                    self.message = errorText?.isEmpty == false
                        ? errorText
                        : "Fan control authorization was cancelled"
                }
                self.authorizationProcess = nil
            }
        }
        try process.run()
        authorizationProcess = process
    }

    private func startPollingStatus() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.readStatus()
        }
    }

    private func readStatus() {
        guard let statusURL,
              let status = try? String(contentsOf: statusURL, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        else { return }

        if status.hasPrefix("active:") {
            if let value = Double(status.dropFirst("active:".count)) {
                isWorking = Int(value) != Int(targetRPM)
            }
            isManual = true
            message = isWorking ? "Applying…" : "Manual"
        } else if status.hasPrefix("error:") {
            let error = String(status.dropFirst("error:".count))
            cleanupSession()
            isManual = false
            isWorking = false
            message = error
        } else if status == "stopped" {
            isManual = false
            isWorking = false
            message = "Automatic"
            cleanupSession()
        }
    }

    private func writeCommand(_ command: String, to url: URL) {
        do {
            try command.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            isWorking = false
            message = error.localizedDescription
        }
    }

    private func cleanupSession() {
        pollTimer?.invalidate()
        pollTimer = nil
        commandURL = nil
        statusURL = nil
        if let sessionDirectory {
            try? FileManager.default.removeItem(at: sessionDirectory)
        }
        sessionDirectory = nil
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum FanControlWorker {
    static func runIfRequested() -> Never? {
        let arguments = CommandLine.arguments
        guard arguments.count == 6, arguments[1] == "--fan-session" else { return nil }

        let status: Int32
        if geteuid() != 0 {
            status = 2
        } else if let target = Double(arguments[2]),
                  let clientPID = Int32(arguments[5]),
                  validateSessionPaths(command: arguments[3], status: arguments[4]) {
            status = run(
                initialTarget: target,
                commandURL: URL(fileURLWithPath: arguments[3]),
                statusURL: URL(fileURLWithPath: arguments[4]),
                clientPID: clientPID
            )
        } else {
            status = 2
        }
        exit(status)
    }

    private static func run(
        initialTarget: Double,
        commandURL: URL,
        statusURL: URL,
        clientPID: Int32
    ) -> Int32 {
        guard let smc = SMCReader() else {
            writeStatus("error:Unable to open the SMC service", to: statusURL)
            return 3
        }

        var automaticRestored = false
        var terminalStatus = "stopped"
        defer {
            if !automaticRestored {
                _ = smc.setAutomaticFans()
            }
            writeStatus(terminalStatus, to: statusURL)
        }

        var lastTarget = initialTarget.rounded()
        if let error = smc.setManualFans(targetRPM: lastTarget) {
            terminalStatus = "error:\(error)"
            return 4
        }
        writeStatus("active:\(Int(lastTarget))", to: statusURL)

        while kill(clientPID, 0) == 0 {
            if let command = try? String(contentsOf: commandURL, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines) {
                if command == "auto" {
                    automaticRestored = smc.setAutomaticFans() == nil
                    if !automaticRestored {
                        terminalStatus = "error:Unable to restore automatic fan control"
                    }
                    return automaticRestored ? 0 : 5
                }

                if let target = Double(command), target != lastTarget {
                    if let error = smc.setManualFans(targetRPM: target) {
                        terminalStatus = "error:\(error)"
                        return 6
                    }
                    lastTarget = target.rounded()
                    writeStatus("active:\(Int(lastTarget))", to: statusURL)
                }
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return 0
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
            && directory.lastPathComponent.hasPrefix("mmonitor-fan-")
            && isTemporaryPath
    }

    private static func writeStatus(_ status: String, to url: URL) {
        try? status.write(to: url, atomically: true, encoding: .utf8)
    }
}

private enum FanControlError: LocalizedError {
    case missingExecutable

    var errorDescription: String? {
        "Unable to locate the fan control executable"
    }
}
