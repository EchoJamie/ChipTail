import CoreGraphics

enum Swallow {
    // Sample the middle of each eighth of the original wingbeat.
    // The far wing stays visible while the near wing crosses the body.
    private static let stroke: [(tipX: CGFloat, tipY: CGFloat, wristX: CGFloat, wristY: CGFloat,
                                 farX: CGFloat, farY: CGFloat)] = [
        (13,   6,   28,   5.5,  33,   3),
        (16,   5,   30,   3,    34,   2),
        (28,   8,   38,   9,    33,   2),
        (25,  34,   42,  38,    27,   7),
        (19,  38,   38,  38,    37,  36.5),
        (17,  35,   33,  34,    30,  18),
        (34,  21,   37,  15,    26,   3),
        (16,   7,   30,   5,    33,   2.5)
    ]

    // Hold the first pose in quarter-frame increments as the load rises.
    static let spread = 1.0 / Double(stroke.count)

    static func glideEnd(at cycles: Double) -> Double {
        let extra = (max(0, 1.5 - cycles) * 10).rounded()
        return spread * (1 + extra / 4)
    }

    // Map both sections separately so a change of pace preserves the current pose.
    static func retime(_ phase: Double, from old: Double, to new: Double) -> Double {
        if phase < old { return phase * new / old }
        return new + (phase - old) * (1 - new) / (1 - old)
    }

    static let frames = runnerCycle(Array(stroke.indices)) { c, frame in
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let a = stroke[frame]
        let phase = (CGFloat(frame) + 0.5) * 2 * .pi / CGFloat(stroke.count)
        let y = 19.4 + 2.1 * cos(phase - 1.0)
        let head = 16.9 + 0.7 * cos(phase - 1.2)
        let tail = 21 + 3.4 * cos(phase - 1.9)
        let fork = 8.75 + 0.85 * cos(phase - 0.5)

        func wing(far: Bool) {
            let x = far ? a.farX : a.tipX
            let tip = far ? a.farY : a.tipY
            let depth = min(1, max(-1, (y - tip) / 12))
            let wristX = far ? x + 10 : a.wristX
            let wristY = far ? tip - depth * 0.5 : a.wristY
            let root: CGFloat = far ? 53 : 44
            c.setFillColor(gray: 0, alpha: far ? 0.82 : 1)
            c.move(to: p(root, y))
            c.addCurve(to: p(x, tip), control1: p(root - 1, wristY + 4 * depth), control2: p(wristX, wristY))
            c.addCurve(to: p(x + 5, tip + 5.6 * depth), control1: p(x - 3.8, tip + 0.3 * depth),
                       control2: p(x - 0.7, tip + 4.1 * depth))
            c.addCurve(to: p(x + 7, tip + 8.5 * depth), control1: p(x + 2, tip + 4.9 * depth),
                       control2: p(x + 1.4, tip + 7.7 * depth))
            c.addQuadCurve(to: p(root - 14, y), control: p(x + 9, tip + 9.25 * depth))
            c.closePath()
            c.fillPath()
        }

        wing(far: true)
        c.setFillColor(gray: 0, alpha: 1)
        c.move(to: p(5, tail - fork))
        c.addCurve(to: p(25, y - 3), control1: p(12, tail - fork + 4.5), control2: p(18, y - 2))
        c.addCurve(to: p(45, head - 5), control1: p(35, y - 4), control2: p(39, head - 3.5))
        c.addCurve(to: p(65, head - 1), control1: p(51, head - 14), control2: p(63, head - 11))
        c.addQuadCurve(to: p(70.5, head + 1.5), control: p(70.5, head + 0.75))
        c.addQuadCurve(to: p(64.5, head + 4), control: p(70.5, head + 2.5))
        c.addCurve(to: p(25, y + 5.5), control1: p(60, y + 13.5), control2: p(40, y + 13.5))
        c.addCurve(to: p(7, tail + fork), control1: p(18, y + 2.5), control2: p(13, tail + fork - 4))
        c.addQuadCurve(to: p(6, tail + fork - 2.5), control: p(4, tail + fork + 1.1))
        c.addQuadCurve(to: p(15, tail + 0.5), control: p(10, tail + 2))
        c.addQuadCurve(to: p(4, tail - fork + 2), control: p(10, tail - 1.5))
        c.addQuadCurve(to: p(5, tail - fork), control: p(2.5, tail - fork - 0.4))
        c.closePath()
        c.addEllipse(in: CGRect(x: 54.25, y: head - 3.5, width: 5.7, height: 6.5))
        c.fillPath(using: .evenOdd)
        wing(far: false)
    }
}
