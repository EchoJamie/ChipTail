import CoreGraphics

enum Cat {
    private static let stride = Stride(body: (23, 32), hind: (17.25, 1), fore: (15.5, 1))

    private static func tailRoot(_ hip: Stride.Point) -> CGPoint {
        CGPoint(x: hip.x - 6.5, y: hip.y - 1.5)
    }

    // Move the torso as a unit. The shoulder and pelvis can dip independently,
    // but the leg sockets must not slide along the back.
    private static func pose(hip: Stride.Point, backY: CGFloat, chestY: CGFloat, headY: CGFloat, tailY: CGFloat,
                             rear: Stride.Paw, farRear: Stride.Paw, front: Stride.Paw, farFront: Stride.Paw,
                             hocks: (CGFloat, CGFloat)) -> RunningPose {
        let root = tailRoot(hip)
        let span: CGFloat = 16
        let dy = root.y - tailY
        let tip = (root.x - sqrt(span * span - dy * dy), tailY)
        return stride.pose(hip: hip, backY: backY, chestY: chestY, headY: headY, tip: tip,
                           rear: rear, farRear: farRear, front: front, farFront: farFront, hocks: hocks)
    }

    // Split the two handovers in half, keeping all six original footfalls on the same clock.
    static let frameTimes = [0, 2, 4, 5, 6, 8, 10, 11, 12].map { Double($0) / 12 }

    // Catch on the forepaws, load the hindquarters, then lift into the next stride.
    static let poses = [
        pose(hip: (26.5, 16), backY: 11, chestY: 22.25, headY: 18.5, tailY: 17.5,
             rear: (12, 29, 158), farRear: (18, 28, 125),
             front: (63, 31, 40), farFront: (60, 34, 0), hocks: (145, 112)),
        pose(hip: (27.75, 17), backY: 12, chestY: 24, headY: 21, tailY: 20,
             rear: (18, 30, 99), farRear: (23, 28, 71),
             front: (61, 36, 0), farFront: (50, 34, 0), hocks: (83, 64)),
        pose(hip: (27.25, 18.5), backY: 11, chestY: 26, headY: 22, tailY: 22,
             rear: (27, 31, 55), farRear: (32, 30, 32),
             front: (51, 36, 0), farFront: (40, 34, 0), hocks: (55, 53)),
        pose(hip: (26.625, 19.75), backY: 11.25, chestY: 25, headY: 21.25, tailY: 21.5,
             rear: (30.5, 31.5, 40), farRear: (31, 32, 16),
             front: (46, 36, 0), farFront: (43.5, 33, 67.5), hocks: (51, 67.5)),
        pose(hip: (26, 21), backY: 11.5, chestY: 24, headY: 20.5, tailY: 21,
             rear: (34, 32, 25), farRear: (30, 34, 0),
             front: (41, 36, 0), farFront: (47, 32, 135), hocks: (47, 82)),
        pose(hip: (25.75, 22.5), backY: 14, chestY: 21, headY: 17.75, tailY: 20,
             rear: (31, 36, 0), farRear: (20, 34, 0),
             front: (45, 33, 122), farFront: (55, 31, 108), hocks: (61, 127)),
        pose(hip: (26.25, 19), backY: 12.25, chestY: 21.5, headY: 17.25, tailY: 17.5,
             rear: (21, 36, 0), farRear: (13, 30, 153),
             front: (55, 32, 102), farFront: (63, 30, 64), hocks: (118, 144)),
        pose(hip: (26.375, 17.5), backY: 11.625, chestY: 21.875, headY: 17.875, tailY: 17.5,
             rear: (16.5, 32.5, 79), farRear: (15.5, 29, 139),
             front: (59, 31.5, 71), farFront: (61.5, 32, 32), hocks: (131.5, 128))
    ]

    static func drawTorso(in c: CGContext, pose: RunningPose) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let hx = pose.head.x, hy = pose.head.y
        let tx = pose.tip.x, ty = pose.tip.y
        let bx = pose.back.x, by = pose.back.y - 4
        let sx = pose.chest.x, sy = pose.chest.y

        // One stroked centerline keeps the thickness constant through the bend.
        let radius: CGFloat = 2.7
        let root = tailRoot(pose.hip)
        let slope = (pose.back.y - 1 + radius - root.y) / 10
        c.setLineWidth(2 * radius)
        c.move(to: p(tx, ty))
        c.addCurve(to: root, control1: p(tx + 6, ty + 1.5), control2: p(root.x - 5, root.y - 5 * slope))
        c.strokePath()

        // Join both outlines perpendicular to the tail, matching its tangent.
        let ry = radius / hypot(1, slope)
        let top = p(root.x + slope * ry, root.y - ry)
        let bottom = p(root.x - slope * ry, root.y + ry)
        c.move(to: top)
        c.addCurve(to: p(bx, by), control1: p(top.x + 6, top.y + 6 * slope), control2: p(bx - 9, by))
        c.addCurve(to: p(hx - 5, hy - 3), control1: p(bx + 9, by), control2: p(sx - 3, sy - 9))
        c.addLine(to: p(hx - 3, hy + 5))
        // Lift the belly with the arch of the back.
        let belly = by + 18
        c.addCurve(to: p(bx, belly), control1: p(sx - 4, sy + 5), control2: p(bx + 6, belly))
        c.addCurve(to: bottom, control1: p(bottom.x + 2, belly), control2: p(bottom.x + 3, bottom.y + 3 * slope))
        c.fillPath()

        pose.blendLegs(in: c, belly: belly)
    }

    static let frames = runnerCycle(poses) { c, pose in
        pose.drawLegs(in: c, hindWidth: 5.2)
        drawTorso(in: c, pose: pose)

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let hx = pose.head.x, hy = pose.head.y
        c.translateBy(x: hx - 2.5, y: hy - 0.5)
        c.rotate(by: (hy - 19) * 0.04)
        c.scaleBy(x: 0.9, y: 0.9)
        c.move(to: p(-12, -3))
        c.addQuadCurve(to: p(-8.5, -14.5), control: p(-11.5, -11))
        c.addQuadCurve(to: p(-5, -14.5), control: p(-6.8, -17))
        c.addLine(to: p(-1.5, -9))
        c.addQuadCurve(to: p(3.5, -9), control: p(1, -10))
        c.addQuadCurve(to: p(8.5, -15), control: p(7, -14))
        c.addQuadCurve(to: p(10.5, -4), control: p(12, -17))
        c.addCurve(to: p(1, 9), control1: p(18, 5), control2: p(10, 9))
        c.addCurve(to: p(-12, -3), control1: p(-11, 9), control2: p(-17, 5))
        c.fillPath()

        // Leave only the inner ears and eyes transparent.
        c.setBlendMode(.clear)
        c.move(to: p(-9.4, -6.5))
        c.addQuadCurve(to: p(-6.9, -12.5), control: p(-8.8, -11))
        c.addLine(to: p(-4.1, -8.3))
        c.closePath()
        c.move(to: p(5.4, -8.2))
        c.addLine(to: p(8.7, -12.6))
        c.addLine(to: p(8.9, -6.3))
        c.closePath()
        c.fillPath()
        pose.cutOutEyes(in: c)
    }
}
