import CoreGraphics

enum Hare {
    // Catch on the short forepaws, tuck the hocks, push off together and float.
    private static let stride = Stride(body: (23, 30), hind: (17.5, 2), fore: (11, 0.75))
    static let poses = [
        stride.pose(hip: (27.75, 15.75), backY: 12.25, chestY: 22.75, headY: 18, tip: (35, 5.5),
                    rear: (12, 27.5, 158), farRear: (16, 29, 142),
                    front: (56.5, 32, 34), farFront: (61, 28, 35), hocks: (153, 135)),
        stride.pose(hip: (28.5, 18), backY: 12.5, chestY: 26, headY: 20, tip: (35.5, 5.5),
                    rear: (16, 33, 117), farRear: (23, 32, 87),
                    front: (56, 36, 0), farFront: (62, 31, 30), hocks: (128, 100)),
        stride.pose(hip: (28.25, 21), backY: 13.5, chestY: 27.5, headY: 22.25, tip: (36.25, 5),
                    rear: (26, 33, 58), farRear: (34, 32, 46),
                    front: (47, 36, 0), farFront: (56, 34, 0), hocks: (87, 62)),
        stride.pose(hip: (27.25, 22.5), backY: 12.5, chestY: 25.5, headY: 21, tip: (35.25, 5),
                    rear: (33, 33, 21), farRear: (38, 32, 16),
                    front: (44, 32, 138), farFront: (47, 34, 0), hocks: (50, 42)),
        stride.pose(hip: (26, 25.25), backY: 13, chestY: 22.5, headY: 19, tip: (33, 5),
                    rear: (40, 36, 0), farRear: (33, 34, 0),
                    front: (46, 31, 126), farFront: (55, 28, 80), hocks: (38, 65)),
        stride.pose(hip: (25.75, 22), backY: 12, chestY: 20.5, headY: 17.5, tip: (31.75, 5),
                    rear: (31, 36, 0), farRear: (24, 34, 0),
                    front: (48, 30, 122), farFront: (55, 27, 99), hocks: (72, 110)),
        stride.pose(hip: (26.25, 17), backY: 12, chestY: 18.75, headY: 17.25, tip: (32.25, 5),
                    rear: (16, 32, 120), farRear: (12, 28, 149),
                    front: (50.5, 29.5, 111), farFront: (55.5, 26, 77), hocks: (126, 147)),
        stride.pose(hip: (27, 14.75), backY: 12, chestY: 19.5, headY: 17, tip: (33, 5.25),
                    rear: (11, 26, 158), farRear: (15, 25.5, 170),
                    front: (54.5, 29.5, 69), farFront: (59, 26, 46), hocks: (154, 142))
    ]

    static func drawTorso(in c: CGContext, pose: RunningPose) {
        let x = pose.hip.x, y = pose.hip.y
        c.fillEllipse(in: CGRect(x: x - 17, y: y - 6, width: 10, height: 10))
        pose.drawBody(in: c, depth: 17)
    }

    static let frames = runnerCycle(poses) { c, pose in
        pose.drawLegs(in: c)
        drawTorso(in: c, pose: pose)

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let hx = pose.head.x, hy = pose.head.y

        // The tip target sets the near ear's direction only. Both outlines stay rigid.
        let base = hy - 6
        func ear(_ root: CGFloat, length: CGFloat, angle: CGFloat) {
            c.saveGState()
            c.translateBy(x: root, y: base)
            c.rotate(by: angle - .pi)
            c.move(to: p(0, -2.25))
            c.addQuadCurve(to: p(length, -3.5), control: p(length * 0.5, -2.25))
            c.addArc(center: p(length, 0), radius: 3.5, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
            c.addQuadCurve(to: p(0, 2.25), control: p(length * 0.45, 4.5))
            c.addQuadCurve(to: p(0, -2.25), control: p(-4.5, 0))
            c.fillPath()
            c.restoreGState()
        }
        ear(hx - 7.5, length: 17.5, angle: atan2(base - pose.tip.y, hx - 7.5 - pose.tip.x))
        ear(hx + 6.5, length: 11, angle: (37 + (hy - 18) * 8) * .pi / 180)

        c.translateBy(x: hx, y: hy - 0.5)
        c.rotate(by: (hy - 19) * 0.035 + (pose.hip.y - 20) * 0.015)
        c.scaleBy(x: 0.9, y: 0.9)

        // A short muzzle sits ahead of the cheek, tapering into a single chin.
        c.move(to: p(-12.5, 0))
        c.addCurve(to: p(11, -1.5), control1: p(-12, -12.5), control2: p(9.5, -14))
        c.addCurve(to: p(13.25, 2.25), control1: p(11.25, 0), control2: p(13.25, 0))
        c.addCurve(to: p(5.25, 8.5), control1: p(13.25, 6), control2: p(9, 8))
        c.addCurve(to: p(-12.5, 0), control1: p(-5, 11), control2: p(-15, 7))
        c.fillPath()

        c.setBlendMode(.clear)
        c.fillEllipse(in: CGRect(x: -4.75, y: -3.5, width: 4.75, height: 5.5))
        c.fillEllipse(in: CGRect(x: 5.5, y: -4, width: 4, height: 5.25))

        // A single curved lip keeps the two incisors together at menu-bar size.
        c.move(to: p(1.5, 3.25))
        c.addQuadCurve(to: p(7, 3), control: p(4.25, 4.25))
        c.addQuadCurve(to: p(4.9, 5.25), control: p(7, 5.85))
        c.addQuadCurve(to: p(3.6, 5.5), control: p(4.25, 2.5))
        c.addQuadCurve(to: p(1.5, 3.25), control: p(1.5, 6.1))
        c.fillPath()
    }
}
