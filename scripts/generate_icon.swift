#!/usr/bin/env swift
import AppKit

// Draw the master in a 1024-point coordinate space, with positive y pointing up.
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let size = 1024
let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                       bytesPerRow: 0, space: space,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: Int, _ opacity: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: opacity)
}

func paint(_ path: CGPath, _ stops: [CGColor], from: CGPoint, to: CGPoint,
           shadow: CGColor, offset: CGFloat, blur: CGFloat) {
    canvas.saveGState()
    canvas.setShadow(offset: CGSize(width: 0, height: -offset), blur: blur, color: shadow)
    canvas.setFillColor(stops.last!)
    canvas.addPath(path)
    canvas.fillPath(using: .evenOdd)
    canvas.restoreGState()

    canvas.saveGState()
    canvas.addPath(path)
    canvas.clip(using: .evenOdd)
    let gradient = CGGradient(colorsSpace: space, colors: stops as CFArray, locations: nil)!
    canvas.drawLinearGradient(gradient, start: from, end: to,
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    canvas.setStrokeColor(color(0xffffff, 0.3))
    canvas.setLineWidth(6)
    canvas.addPath(path)
    canvas.strokePath()
    canvas.restoreGState()
}

// Continuous corners with the standard macOS icon inset.
let tile = CGMutablePath()
var turn = CGAffineTransform(translationX: 512, y: 512)
tile.move(to: CGPoint(x: 512, y: 924))
for _ in 0..<4 {
    tile.addLine(to: CGPoint(x: -128, y: 412), transform: turn)
    tile.addCurve(to: CGPoint(x: -412, y: 128),
                  control1: CGPoint(x: -338, y: 412), control2: CGPoint(x: -412, y: 338),
                  transform: turn)
    turn = turn.rotated(by: .pi / 2)
}
tile.closeSubpath()
paint(tile, [color(0xffc659), color(0xff852b), color(0xef5014), color(0xb63615)],
      from: CGPoint(x: 380, y: 924), to: CGPoint(x: 644, y: 100),
      shadow: color(0x35170a, 0.28), offset: 18, blur: 32)

// The shell, stem and cap share a single tilt. Keep the CPU bars upright.
canvas.translateBy(x: 502, y: 494)
let tilt = -CGFloat.pi / 8
canvas.rotate(by: tilt)
let shell = CGMutablePath()
shell.move(to: CGPoint(x: -201, y: 29))
shell.addQuadCurve(to: CGPoint(x: 201, y: 29), control: CGPoint(x: 0, y: 0))
shell.addCurve(to: CGPoint(x: 19, y: -245), control1: CGPoint(x: 200, y: -160),
               control2: CGPoint(x: 96, y: -171))
shell.addQuadCurve(to: CGPoint(x: -19, y: -245), control: CGPoint(x: 0, y: -265))
shell.addCurve(to: CGPoint(x: -201, y: 29), control1: CGPoint(x: -96, y: -171),
               control2: CGPoint(x: -200, y: -160))
shell.closeSubpath()
for (index, height) in [68, 116, 85].enumerated() {
    let rect = CGRect(x: -111 + index * 63, y: -142, width: 37, height: height)
    shell.addRoundedRect(in: rect, cornerWidth: 18.5, cornerHeight: 18.5,
                         transform: CGAffineTransform(rotationAngle: -tilt))
}
paint(shell, [color(0xffffff), color(0xffefd1), color(0xffcd85)],
      from: CGPoint(x: -50, y: 30), to: CGPoint(x: 120, y: -220),
      shadow: color(0x902600, 0.45), offset: 17, blur: 24)

let cap = CGMutablePath()
cap.move(to: CGPoint(x: -242, y: 108))
cap.addCurve(to: CGPoint(x: -27, y: 254), control1: CGPoint(x: -242, y: 206),
             control2: CGPoint(x: -125, y: 251))
cap.addCurve(to: CGPoint(x: 13, y: 348), control1: CGPoint(x: -26, y: 298),
             control2: CGPoint(x: -9, y: 329))
cap.addCurve(to: CGPoint(x: 63, y: 305), control1: CGPoint(x: 50, y: 382),
             control2: CGPoint(x: 93, y: 335))
cap.addQuadCurve(to: CGPoint(x: 35, y: 254), control: CGPoint(x: 40, y: 285))
cap.addCurve(to: CGPoint(x: 242, y: 108), control1: CGPoint(x: 125, y: 251),
             control2: CGPoint(x: 242, y: 206))
cap.addQuadCurve(to: CGPoint(x: 194, y: 61), control: CGPoint(x: 242, y: 62))
cap.addQuadCurve(to: CGPoint(x: -194, y: 61), control: CGPoint(x: 0, y: 36))
cap.addQuadCurve(to: CGPoint(x: -242, y: 108), control: CGPoint(x: -242, y: 62))
cap.closeSubpath()
paint(cap, [color(0x924527), color(0x6c2916), color(0x461708)],
      from: CGPoint(x: -200, y: 290), to: CGPoint(x: 200, y: 25),
      shadow: color(0x8e2700, 0.4), offset: 14, blur: 20)

let image = canvas.makeImage()!
let iconset = URL(fileURLWithPath: "AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                               bytesPerRow: 0, space: space,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.interpolationQuality = .high
        bitmap.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let data = NSBitmapImageRep(cgImage: bitmap.makeImage()!).representation(using: .png, properties: [:])!
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x.png" : ".png")
        try data.write(to: iconset.appendingPathComponent(name))
        if pixels == size { try data.write(to: URL(fileURLWithPath: "icon_1024.png")) }
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
