import AppKit

struct Leg {
    let root, bend, joint, tip: CGPoint
    let hock: CGPoint?

    func drawForeleg(in c: CGContext, width: CGFloat) {
        // Let the wrist flex against the paw's direction as it plants and folds.
        let mid = CGPoint(x: (bend.x + joint.x) / 2, y: (bend.y + joint.y) / 2)
        let flex = 4 * (tip.x - joint.x)
        let wrist = CGPoint(x: (mid.x + joint.x) / 2 - flex, y: joint.y - 2)
        c.setLineWidth(width * 0.75)
        c.move(to: root)
        c.addLine(to: bend)
        c.addCurve(to: joint, control1: mid, control2: wrist)
        c.strokePath()

        c.setLineWidth(width)
        c.move(to: joint)
        c.addLine(to: tip)
        c.strokePath()
    }

    func drawHindLeg(in c: CGContext, width: CGFloat) {
        c.setLineWidth(width)
        // Soften just the corners, leaving a straight sole on planted paws.
        func inset(_ a: CGPoint, toward b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * 0.25, y: a.y + (b.y - a.y) * 0.25)
        }
        c.move(to: root)
        c.addLine(to: inset(bend, toward: root))
        c.addQuadCurve(to: inset(bend, toward: hock ?? joint), control: bend)
        if let hock {
            c.addLine(to: inset(hock, toward: bend))
            c.addQuadCurve(to: inset(hock, toward: joint), control: hock)
        }
        c.addLine(to: inset(joint, toward: hock ?? bend))
        c.addQuadCurve(to: inset(joint, toward: tip), control: joint)
        c.addLine(to: tip)
        c.strokePath()
    }
}

struct Stride {
    typealias Point = (x: CGFloat, y: CGFloat)
    typealias Paw = (x: CGFloat, y: CGFloat, degrees: CGFloat)
    typealias Lengths = (leg: CGFloat, paw: CGFloat)

    let body: (chest: CGFloat, head: CGFloat)
    let hind, fore: Lengths

    func pose(hip: Point, backY: CGFloat, chestY: CGFloat, headY: CGFloat, tip: Point,
              rear: Paw, farRear: Paw, front: Paw, farFront: Paw,
              hocks: (near: CGFloat, far: CGFloat)) -> RunningPose {
        // Work back from the paw. A keyed hock takes part of the same fixed leg length.
        func leg(_ root: CGPoint, _ paw: Paw, heel: CGFloat? = nil) -> Leg {
            let front = heel == nil
            let size = front ? fore : hind
            func pivot(from end: CGPoint, length: CGFloat, degrees: CGFloat) -> CGPoint {
                let angle = degrees * .pi / 180
                return CGPoint(x: end.x - length * cos(angle), y: end.y - length * sin(angle))
            }
            let tip = CGPoint(x: paw.x, y: paw.y)
            let joint = pivot(from: tip, length: size.paw, degrees: paw.degrees)
            let heelLength = heel == nil ? 0 : size.leg * 0.3
            let hock = heel.map { pivot(from: joint, length: heelLength, degrees: $0) }
            let target = hock ?? joint
            let dx = target.x - root.x, dy = target.y - root.y
            let reach = hypot(dx, dy)
            let length = size.leg - heelLength
            let upper = length * (front ? 0.4 : 0.5)
            let lower = length - upper
            precondition(reach > 0 && abs(upper - lower) <= reach && reach <= upper + lower)
            let along = (reach * reach + upper * upper - lower * lower) / (2 * reach)
            let offset = (front ? -1 : 1) * sqrt(max(0, upper * upper - along * along))
            let bend = CGPoint(x: root.x + (dx * along + dy * offset) / reach,
                               y: root.y + (dy * along - dx * offset) / reach)
            return Leg(root: root, bend: bend, joint: joint, tip: tip, hock: hock)
        }

        // Keep the leg sockets fixed along the torso as the pelvis and shoulders take turns loading.
        let back = (hip.x + body.chest / 2, backY)
        let chest: Point = (hip.x + body.chest, chestY)
        let head = (hip.x + body.head, headY)
        return RunningPose(hip: hip, back: back, chest: chest, head: head, tip: tip,
                           rear: leg(CGPoint(x: hip.x, y: hip.y + 2), rear, heel: hocks.near),
                           farRear: leg(CGPoint(x: hip.x, y: hip.y + 1), farRear, heel: hocks.far),
                           front: leg(CGPoint(x: chest.x, y: chest.y), front),
                           farFront: leg(CGPoint(x: chest.x + 1, y: chest.y - 1), farFront))
    }
}

struct RunningPose {
    let hip, back, chest, head, tip: Stride.Point
    let rear, farRear, front, farFront: Leg

    func drawLegs(in c: CGContext, hindWidth: CGFloat = 6) {
        farRear.drawHindLeg(in: c, width: hindWidth - 0.5)
        rear.drawHindLeg(in: c, width: hindWidth)
        farFront.drawForeleg(in: c, width: 4.9)
        front.drawForeleg(in: c, width: 5.3)
    }

    func drawBody(in c: CGContext, depth: CGFloat) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let x = hip.x, y = hip.y
        let bx = back.x, by = back.y
        let belly = by + depth

        c.move(to: p(x - 9, y))
        c.addCurve(to: p(bx, by), control1: p(x - 9, y - 7), control2: p(bx - 10, by))
        c.addCurve(to: p(head.x - 5, head.y - 3), control1: p(bx + 8, by), control2: p(chest.x - 3, chest.y - 7))
        c.addLine(to: p(head.x - 3, head.y + 5))
        c.addCurve(to: p(bx, belly), control1: p(chest.x - 4, chest.y + 5), control2: p(bx + 6, belly))
        c.addCurve(to: p(x - 9, y), control1: p(bx - 8, belly), control2: p(x - 9, y + 11))
        c.fillPath()
        blendLegs(in: c, belly: belly, inset: 1.25)
    }

    func blendLegs(in c: CGContext, belly: CGFloat, inset: CGFloat = 0) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let bx = back.x
        // Round the inside of each leg into the belly, leaving the paw free.
        func blend(_ leg: Leg, _ side: CGFloat) {
            let base = leg.hock ?? leg.bend
            let x = (base.x + leg.joint.x) / 2
            let y = (base.y + leg.joint.y) / 2
            c.move(to: p(bx, belly - 5))
            c.addLine(to: p(bx, belly))
            c.addCurve(to: p(x + side * inset, y + inset),
                       control1: p(bx - side * (6 - inset), belly),
                       control2: p(x + side * 3, belly + 1.5 + inset))
            c.addLine(to: base)
            c.addLine(to: leg.bend)
            c.addLine(to: leg.root)
            c.fillPath()
        }

        blend(rear, 1)
        blend(farRear, 1)
        blend(front, -1)
        blend(farFront, -1)
    }

    func cutOutEyes(in c: CGContext) {
        c.setBlendMode(.clear)
        c.fillEllipse(in: CGRect(x: -3.9, y: -2.7, width: 4.4, height: 6.4))
        c.fillEllipse(in: CGRect(x: 5.8, y: -3.3, width: 3.9, height: 6))
    }
}

// All animals use the same 33 × 18 pt canvas at 2×.
func runnerCycle<Pose>(_ poses: [Pose], draw: (CGContext, Pose) -> Void) -> [CGImage] {
    poses.map { pose in
        let c = CGContext(data: nil, width: 66, height: 36, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 36)
        c.scaleBy(x: 0.9, y: -0.9)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        draw(c, pose)
        return c.makeImage()!
    }
}

enum MenuIcon: String, CaseIterable {
    case squirrel, cat, hare, swallow, gauge

    var name: String {
        switch self {
        case .squirrel: return L("栗鼠", "Squirrel")
        case .cat: return L("踏雪猫", "Tuxedo Cat")
        case .hare: return L("长耳兔", "Hare")
        case .swallow: return L("燕子", "Swallow")
        case .gauge: return L("仪表", "Gauge")
        }
    }

    var width: CGFloat {
        guard let frame = frames.first else { return 18 }
        return CGFloat(frame.width) / 2
    }

    var stillFrame: CGImage? {
        switch self {
        case .squirrel: return Squirrel.frames[1]
        case .cat: return Cat.frames[6]
        case .hare: return Hare.frames[5]
        case .swallow: return Swallow.frames[2]
        case .gauge: return nil
        }
    }

    var frames: [CGImage] {
        switch self {
        case .squirrel: return Squirrel.frames
        case .cat: return Cat.frames
        case .hare: return Hare.frames
        case .swallow: return Swallow.frames
        case .gauge: return []
        }
    }
}
