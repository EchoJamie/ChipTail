import CoreGraphics

enum Squirrel {
    // Two low steps per cycle. The tail swings once as the diagonal pairs trade support.
    private static let stride = Stride(body: (20, 27), hind: (15.5, 1), fore: (12, 0.75))
    static let poses = [
        stride.pose(hip: (30, 20.5), backY: 11, chestY: 23.5, headY: 18.5, tip: (13, 6),
                    rear: (21, 32, 130), farRear: (34, 29, 43),
                    front: (59, 32, 43), farFront: (43, 28, 134), hocks: (130, 55)),
        stride.pose(hip: (31, 19), backY: 11.5, chestY: 25.5, headY: 19.5, tip: (16, 2.5),
                    rear: (18.5, 30.5, 151), farRear: (37, 31, 24),
                    front: (57, 36, 0), farFront: (45, 29, 124), hocks: (150, 48)),
        stride.pose(hip: (30.5, 20.5), backY: 13, chestY: 27, headY: 20.5, tip: (18, 2),
                    rear: (22, 29, 119), farRear: (35, 34, 0),
                    front: (50.5, 36, 0), farFront: (55, 30.25, 87), hocks: (143, 63)),
        stride.pose(hip: (29.5, 22.5), backY: 12.5, chestY: 26, headY: 20, tip: (15.5, 4),
                    rear: (29, 31, 80), farRear: (28.5, 34, 0),
                    front: (44, 36, 0), farFront: (59, 29, 60), hocks: (70, 104)),
        stride.pose(hip: (30, 20), backY: 10.25, chestY: 23, headY: 18, tip: (15, 3.5),
                    rear: (34, 31, 43), farRear: (20, 30, 135),
                    front: (42, 31, 135), farFront: (60, 30, 38), hocks: (56, 141)),
        stride.pose(hip: (31, 19), backY: 11, chestY: 25, headY: 19, tip: (13.5, 5),
                    rear: (37, 33, 21), farRear: (19, 30, 150),
                    front: (46, 30, 115), farFront: (58, 34, 0), hocks: (47, 155)),
        stride.pose(hip: (30.5, 20.5), backY: 12.5, chestY: 26.5, headY: 20.5, tip: (11.5, 6.5),
                    rear: (36, 36, 0), farRear: (23, 28.5, 122),
                    front: (55.5, 30.5, 92), farFront: (51.5, 34, 0), hocks: (60, 140)),
        stride.pose(hip: (29.5, 23), backY: 12, chestY: 25.5, headY: 19.75, tip: (12, 8),
                    rear: (29.5, 36, 0), farRear: (29, 30.5, 80),
                    front: (58, 30, 54), farFront: (45, 34, 0), hocks: (104, 66))
    ]

    static func drawTorso(in c: CGContext, pose: RunningPose) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let x = pose.hip.x, y = pose.hip.y
        // Swing the whole curl from its root. The tip sets direction, never scale.
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: atan2(y - pose.tip.y, x - pose.tip.x) - .pi / 4)
        c.move(to: p(0, 6))
        c.addCurve(to: p(-16, -16), control1: p(-29, 10), control2: p(-36, -15))
        c.addCurve(to: p(-9, -7), control1: p(-5, -17), control2: p(-3, -10))
        c.addCurve(to: p(0, 0), control1: p(-19, -9), control2: p(-18, -2))
        c.fillPath()
        c.restoreGState()
        pose.drawBody(in: c, depth: 16.5)
    }

    static let frames = runnerCycle(poses) { c, pose in
        pose.drawLegs(in: c, hindWidth: 5.5)
        drawTorso(in: c, pose: pose)

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        c.translateBy(x: pose.head.x, y: pose.head.y)
        c.rotate(by: (pose.head.y - 19) * 0.035 + (pose.hip.y - 20) * 0.015)
        c.scaleBy(x: 0.9, y: 0.9)

        // Both ears sweep back, with a little more of the near ear showing.
        c.move(to: p(-9, -4))
        c.addCurve(to: p(-11, -13), control1: p(-12, -7), control2: p(-15, -11.5))
        c.addCurve(to: p(-2, -7), control1: p(-7, -14.5), control2: p(-3.5, -11))
        c.move(to: p(2, -7))
        c.addCurve(to: p(3, -12.75), control1: p(-0.5, -10), control2: p(0, -12.75))
        c.addCurve(to: p(9, -5), control1: p(7, -12.75), control2: p(9, -9))
        c.fillPath()

        c.move(to: p(-10.5, -2))
        c.addCurve(to: p(11, -2), control1: p(-9, -12.5), control2: p(8.5, -12))
        c.addQuadCurve(to: p(13, 1.5), control: p(15.5, 0))
        c.addCurve(to: p(3, 8.25), control1: p(15, 6), control2: p(9, 11))
        c.addCurve(to: p(-10.5, -2), control1: p(-7, 13.5), control2: p(-21, 5))
        c.fillPath()

        c.setBlendMode(.clear)
        c.setLineWidth(3)
        c.move(to: p(-9.25, -9.8))
        c.addLine(to: p(-7, -8.25))
        c.move(to: p(3.6, -9.75))
        c.addLine(to: p(5, -8.75))
        c.strokePath()
        c.fillEllipse(in: CGRect(x: -4.5, y: -3.5, width: 5.5, height: 5.8))
        c.fillEllipse(in: CGRect(x: 4.5, y: -3.6, width: 4.6, height: 5.3))
    }
}
