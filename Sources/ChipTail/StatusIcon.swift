import AppKit

enum Pace {
    static func cyclesPerSecond(_ load: Double) -> Double {
        let idle = 1 - min(100, max(0, load)) / 100
        return 1 + 2 * idle
    }

    static func next(_ load: Double, after previous: Double) -> Double {
        let target = cyclesPerSecond(load)
        return previous + (target - previous) * (target > previous ? 0.6 : 0.4)
    }

    static func playbackRate(_ cycles: Double, for icon: MenuIcon) -> Double {
        // Two steps per squirrel cycle, peaking at four steps per second.
        icon == .squirrel ? (cycles + 1) / 2 : cycles
    }
}

final class StatusIcon: NSView {
    private let ink = CALayer()
    private let mask = CALayer()
    private let gauge = NSImageView()
    private var currentIcon: MenuIcon?
    private var cyclesPerSecond = Pace.cyclesPerSecond(0)
    private var playbackRate: Float = 0
    var sleeping = false { didSet { syncSpeed() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(ink)
        ink.mask = mask
        mask.contentsScale = 2
        addSubview(gauge)
        updateTint()
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        let y = round(bounds.midY) - 9
        let width = currentIcon?.width ?? 0
        ink.frame = CGRect(x: round(bounds.midX - width / 2), y: y, width: width, height: 18)
        mask.frame = ink.bounds
        gauge.frame = CGRect(x: round(bounds.midX) - 9, y: y, width: 18, height: 18)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    private func updateTint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            ink.backgroundColor = NSColor.textColor.cgColor
        }
    }

    private func display(_ icon: MenuIcon, playing: Bool, previousRate: Double) {
        let changed = icon != currentIcon
        let old = icon == .swallow ? Swallow.glideEnd(at: previousRate) : 0
        let glide = icon == .swallow ? Swallow.glideEnd(at: cyclesPerSecond) : 0
        guard changed || playing != (playbackRate > 0) || (playing && old != glide) else { return }

        let now = CACurrentMediaTime()
        if changed {
            currentIcon = icon
            needsLayout = true
            gauge.isHidden = icon != .gauge
            ink.isHidden = icon == .gauge
            mask.contents = icon.stillFrame
            mask.timeOffset = 0
        } else if playing && old != glide {
            let phase = mask.convertTime(now, from: nil).truncatingRemainder(dividingBy: 1)
            mask.timeOffset = Swallow.retime(phase, from: old, to: glide)
        }
        guard playing else {
            mask.removeAnimation(forKey: "stride")
            return
        }
        mask.beginTime = ink.convertTime(now, from: nil)
        let frames = icon.frames
        let animation = CAKeyframeAnimation(keyPath: "contents")
        animation.values = frames
        animation.duration = 1
        animation.calculationMode = .discrete
        animation.repeatCount = .infinity
        if icon == .cat {
            animation.keyTimes = Cat.frameTimes.map { NSNumber(value: $0) }
        } else if icon == .swallow {
            // A zero beginTime would restart the beat whenever we replace its timing.
            animation.beginTime = -animation.duration
            if glide > Swallow.spread {
                animation.keyTimes = (0...frames.count).map {
                    NSNumber(value: Swallow.retime(Double($0) / Double(frames.count), from: Swallow.spread, to: glide))
                }
            }
        }
        mask.add(animation, forKey: "stride")
    }

    func update(load: Double, icon: MenuIcon) {
        let previous = cyclesPerSecond
        cyclesPerSecond = Pace.next(load, after: previous)
        let playing = icon != .gauge && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        display(icon, playing: playing, previousRate: previous)
        if icon == .gauge { gauge.image = Self.gaugeImage(load) }
        playbackRate = playing ? Float(Pace.playbackRate(cyclesPerSecond, for: icon)) : 0
        syncSpeed()
    }

    // Anchor the local timeline before changing speed so the paws never jump back to frame one.
    private func syncSpeed() {
        let speed = sleeping ? 0 : playbackRate
        guard mask.speed != speed else { return }
        let now = CACurrentMediaTime()
        let phase = mask.convertTime(now, from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.beginTime = ink.convertTime(now, from: nil)
        mask.timeOffset = phase
        mask.speed = speed
        CATransaction.commit()
    }

    static func gaugeImage(_ load: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let circle = NSBezierPath(ovalIn: CGRect(x: 1.5, y: 1.5, width: 15, height: 15))
            circle.lineWidth = 2
            circle.stroke()
            let angle = (225 - 2.7 * load) * .pi / 180
            let needle = NSBezierPath()
            needle.move(to: CGPoint(x: 9, y: 9))
            needle.line(to: CGPoint(x: 9 + 5.25 * cos(angle), y: 9 + 5.25 * sin(angle)))
            needle.lineWidth = 1.8
            needle.lineCapStyle = .round
            needle.stroke()
            NSBezierPath(ovalIn: CGRect(x: 7.5, y: 7.5, width: 3, height: 3)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
