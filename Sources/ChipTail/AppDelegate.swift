import AppKit
import Combine
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    static func main() {
        _ = FanControlWorker.runIfRequested()
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }

    private let monitor = SystemMonitor()
    private let preferences = Preferences.shared
    private let panel = NSPopover()
    private let panelState = PanelState()
    private var statusItem: NSStatusItem!
    private var icon: StatusIcon!
    private var subscription: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: statusItemWidth)
        guard let button = statusItem.button else { return }
        button.action = #selector(togglePanel)
        button.target = self
        button.setAccessibilityLabel("ChipTail 栗动")
        icon = StatusIcon(frame: button.bounds)
        icon.autoresizingMask = [.width, .height]
        button.addSubview(icon)
        panel.behavior = .transient
        panel.delegate = self
        let controller = NSHostingController(rootView: MonitorView(monitor: monitor, panel: panelState))
        controller.sizingOptions = [.preferredContentSize]
        panel.contentViewController = controller

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(refreshIcon), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        for event in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.addObserver(self, selector: #selector(volumesChanged), name: event, object: nil)
        }
        observeInterface()
        observeIcon()
        subscription = monitor.$snapshot
            .compactMap { $0.cpuHistory.last }
            .removeDuplicates { $0.time == $1.time }
            .sink { [weak self] in self?.render($0.usage) }
        monitor.start()
    }

    private func observeIcon() {
        withObservationTracking {
            refreshIcon()
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.observeIcon() }
        }
    }

    private func observeInterface() {
        withObservationTracking {
            panel.appearance = preferences.appearance.appearance
            configureCommands()
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.observeInterface() }
        }
    }

    private func configureCommands() {
        let menu = NSMenu()
        let app = NSMenu(title: "ChipTail")
        menu.addItem(withTitle: "ChipTail", action: nil, keyEquivalent: "").submenu = app
        app.addItem(withTitle: L("关闭", "Close"), action: #selector(NSPopover.performClose(_:)), keyEquivalent: "w").target = panel
        app.addItem(.separator())
        app.addItem(withTitle: L("隐藏 ChipTail", "Hide ChipTail"), action: #selector(hideApp), keyEquivalent: "h").target = self
        app.addItem(withTitle: L("隐藏其他", "Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h").keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: L("全部显示", "Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: L("退出 ChipTail", "Quit ChipTail"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        NSApp.mainMenu = menu
    }

    @objc private func hideApp() {
        if panel.isShown { panel.performClose(nil) }
        NSApp.hide(nil)
    }

    @objc private func refreshIcon() { render(monitor.snapshot.cpu.total) }
    @objc private func volumesChanged() { monitor.volumesChanged() }
    @objc private func sleep() {
        icon.sleeping = true
        monitor.stop()
    }
    @objc private func wake() {
        icon.sleeping = false
        monitor.start()
    }

    private var statusItemWidth: CGFloat {
        preferences.icon.width + 10
    }

    private func render(_ load: Double) {
        let width = statusItemWidth
        if statusItem.length != width { statusItem.length = width }
        icon.update(load: load, icon: preferences.icon)
        statusItem.button?.setAccessibilityValue(String(format: "CPU %.1f%%", load))
    }

    @objc private func togglePanel() {
        if panel.isShown {
            panel.performClose(nil)
        } else if let button = statusItem.button {
            if NSApp.isHidden { NSApp.unhide(nil) }
            monitor.showDetails(true)
            panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if let window = panel.contentViewController?.view.window {
                window.makeKey()
                window.makeFirstResponder(nil)
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        panelState.showsSettings = false
        monitor.showDetails(false)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        FanControlSession.shared.prepareToQuit { [weak self] in
            guard let self else { return }
            self.panelState.showsSettings = false
            if !self.panel.isShown { self.togglePanel() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
    }
}
