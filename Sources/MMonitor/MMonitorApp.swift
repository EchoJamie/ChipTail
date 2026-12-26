import SwiftUI
import AppKit

@main
struct MMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var monitor = SystemMonitor()

    var body: some Scene {
        MenuBarExtra {
            MonitorView(monitor: monitor)
        } label: {
            Image(nsImage: makeGaugeIcon(load: monitor.cpu.total / 100.0))
        }
        .menuBarExtraStyle(.window)
    }

    /// Draw a minimal circle + needle icon, like a simple gauge
    private func makeGaugeIcon(load: Double) -> NSImage {
        let size: CGFloat = 18
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let cx = rect.midX
            let cy = rect.midY
            let radius: CGFloat = 7.5

            NSColor.black.setStroke()

            // Circle
            let circle = NSBezierPath(
                ovalIn: CGRect(x: cx - radius, y: cy - radius,
                               width: radius * 2, height: radius * 2)
            )
            circle.lineWidth = 2.0
            circle.stroke()

            // Needle - angle based on CPU load
            // 0% = 7 o'clock (225°), 100% = 5 o'clock (315°)
            let startDeg: CGFloat = 225
            let endDeg: CGFloat = -45
            let angleDeg = startDeg + (endDeg - startDeg) * CGFloat(min(1, max(0, load)))
            let angleRad = angleDeg * .pi / 180

            let needleLen: CGFloat = radius * 0.7
            let tip = CGPoint(x: cx + needleLen * cos(angleRad),
                              y: cy + needleLen * sin(angleRad))

            let needle = NSBezierPath()
            needle.move(to: CGPoint(x: cx, y: cy))
            needle.line(to: tip)
            needle.lineWidth = 1.8
            needle.lineCapStyle = .round
            needle.stroke()

            // Small center dot
            let dotR: CGFloat = 1.5
            let dot = NSBezierPath(
                ovalIn: CGRect(x: cx - dotR, y: cy - dotR,
                               width: dotR * 2, height: dotR * 2)
            )
            NSColor.black.setFill()
            dot.fill()

            return true
        }
        image.isTemplate = true
        return image
    }
}
