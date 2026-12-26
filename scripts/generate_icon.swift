#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation

// MARK: - Config

let iconSize: CGFloat = 1024
let outputPath = "icon_1024.png"

// MARK: - Squircle path (Apple-style continuous curvature)

func squirclePath(in rect: CGRect, cornerRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let r = min(cornerRadius, min(rect.width, rect.height) / 2)
    let x = rect.origin.x
    let y = rect.origin.y
    let w = rect.width
    let h = rect.height

    // Control point factor for smooth continuous curvature
    let k: CGFloat = 1.28

    path.move(to: CGPoint(x: x + r, y: y))

    // Bottom edge → bottom-right corner
    path.addLine(to: CGPoint(x: x + w - r, y: y))
    path.addCurve(
        to: CGPoint(x: x + w, y: y + r),
        control1: CGPoint(x: x + w - r / k, y: y),
        control2: CGPoint(x: x + w, y: y + r / k)
    )

    // Right edge → top-right corner
    path.addLine(to: CGPoint(x: x + w, y: y + h - r))
    path.addCurve(
        to: CGPoint(x: x + w - r, y: y + h),
        control1: CGPoint(x: x + w, y: y + h - r / k),
        control2: CGPoint(x: x + w - r / k, y: y + h)
    )

    // Top edge → top-left corner
    path.addLine(to: CGPoint(x: x + r, y: y + h))
    path.addCurve(
        to: CGPoint(x: x, y: y + h - r),
        control1: CGPoint(x: x + r / k, y: y + h),
        control2: CGPoint(x: x, y: y + h - r / k)
    )

    // Left edge → bottom-left corner
    path.addLine(to: CGPoint(x: x, y: y + r))
    path.addCurve(
        to: CGPoint(x: x + r, y: y),
        control1: CGPoint(x: x, y: y + r / k),
        control2: CGPoint(x: x + r / k, y: y)
    )

    path.closeSubpath()
    return path
}

// MARK: - Drawing

func generateIcon() {
    let size = Int(iconSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
    ) else {
        print("Failed to create context")
        return
    }

    let fullRect = CGRect(x: 0, y: 0, width: iconSize, height: iconSize)
    let inset: CGFloat = iconSize * 0.03
    let bgRect = fullRect.insetBy(dx: inset, dy: inset)
    let cornerRadius = iconSize * 0.223

    // ── 1. Background squircle with gradient ──

    let bgPath = squirclePath(in: bgRect, cornerRadius: cornerRadius)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Deep navy → vibrant teal gradient (diagonal)
    let bgColors = [
        CGColor(srgbRed: 0.07, green: 0.11, blue: 0.22, alpha: 1.0),   // #121C38
        CGColor(srgbRed: 0.09, green: 0.22, blue: 0.38, alpha: 1.0),   // #173861
        CGColor(srgbRed: 0.10, green: 0.42, blue: 0.55, alpha: 1.0),   // #1A6B8C
        CGColor(srgbRed: 0.00, green: 0.62, blue: 0.73, alpha: 1.0),   // #009EBA
    ]
    let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: bgColors as CFArray,
        locations: [0.0, 0.35, 0.7, 1.0]
    )!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: 0, y: 0),
        end: CGPoint(x: iconSize, y: iconSize),
        options: []
    )

    // Subtle radial glow in center-top area
    let glowColors = [
        CGColor(srgbRed: 0.20, green: 0.70, blue: 0.85, alpha: 0.25),
        CGColor(srgbRed: 0.20, green: 0.70, blue: 0.85, alpha: 0.0),
    ]
    let glowGrad = CGGradient(
        colorsSpace: colorSpace,
        colors: glowColors as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: iconSize * 0.45, y: iconSize * 0.6),
        startRadius: 0,
        endCenter: CGPoint(x: iconSize * 0.45, y: iconSize * 0.6),
        endRadius: iconSize * 0.45,
        options: []
    )

    ctx.restoreGState()

    // ── 2. Gauge track (background arc) ──

    let cx = iconSize / 2
    let cy = iconSize / 2
    let gaugeRadius = iconSize * 0.295
    let trackWidth = iconSize * 0.048

    // Arc spans 240° with gap at bottom (from 210° to -30°)
    let startAngle = CGFloat.pi * 7 / 6     // 210°
    let endAngle = -CGFloat.pi / 6          // -30° (= 330°)

    // Dim white track background
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.15))
    ctx.setLineWidth(trackWidth)
    ctx.setLineCap(.round)
    ctx.addArc(center: CGPoint(x: cx, y: cy), radius: gaugeRadius,
               startAngle: startAngle, endAngle: endAngle, clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // ── 3. Gauge filled arc (showing ~68% usage) ──

    let fillFraction: CGFloat = 0.68
    let totalSweep = startAngle - endAngle  // positive going clockwise
    let fillEndAngle = startAngle - totalSweep * fillFraction

    // Gradient arc: draw it in segments for color effect
    let segments = 40
    let segSweep = (startAngle - fillEndAngle) / CGFloat(segments)

    for i in 0..<segments {
        let t = CGFloat(i) / CGFloat(segments)
        let segStart = startAngle - CGFloat(i) * segSweep
        let segEnd = segStart - segSweep

        // Color: green → yellow → orange as usage increases
        let r: CGFloat = min(1.0, t * 1.8)
        let g: CGFloat = t < 0.5 ? (0.85 + t * 0.3) : max(0.4, 1.15 - t * 1.0)
        let b: CGFloat = 0.2 + (1 - t) * 0.3

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 0.95))
        ctx.setLineWidth(trackWidth)
        ctx.setLineCap(.butt)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: gaugeRadius,
                   startAngle: segStart, endAngle: segEnd - 0.005, clockwise: true)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Round end caps
    for angle in [startAngle, fillEndAngle] {
        let px = cx + gaugeRadius * cos(angle)
        let py = cy + gaugeRadius * sin(angle)
        let capRadius = trackWidth / 2

        let t: CGFloat = angle == startAngle ? 0 : fillFraction
        let r: CGFloat = min(1.0, t * 1.8)
        let g: CGFloat = t < 0.5 ? (0.85 + t * 0.3) : max(0.4, 1.15 - t * 1.0)
        let b: CGFloat = 0.2 + (1 - t) * 0.3

        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 0.95))
        ctx.fillEllipse(in: CGRect(x: px - capRadius, y: py - capRadius,
                                    width: capRadius * 2, height: capRadius * 2))
        ctx.restoreGState()
    }

    // ── 4. Tick marks ──

    let tickCount = 12
    let tickInnerRadius = gaugeRadius + trackWidth / 2 + iconSize * 0.018
    let tickOuterRadius = tickInnerRadius + iconSize * 0.028
    let tickSweep = startAngle - endAngle

    for i in 0...tickCount {
        let t = CGFloat(i) / CGFloat(tickCount)
        let angle = startAngle - tickSweep * t

        let inner = CGPoint(x: cx + tickInnerRadius * cos(angle),
                            y: cy + tickInnerRadius * sin(angle))
        let outer = CGPoint(x: cx + tickOuterRadius * cos(angle),
                            y: cy + tickOuterRadius * sin(angle))

        let isMain = i % 3 == 0
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: isMain ? 0.7 : 0.35))
        ctx.setLineWidth(isMain ? iconSize * 0.008 : iconSize * 0.004)
        ctx.setLineCap(.round)
        ctx.move(to: inner)
        ctx.addLine(to: outer)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // ── 5. Needle ──

    let needleAngle = startAngle - tickSweep * fillFraction
    let needleLength = gaugeRadius * 0.72
    let needleTip = CGPoint(x: cx + needleLength * cos(needleAngle),
                            y: cy + needleLength * sin(needleAngle))

    // Needle shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 2, height: -2), blur: 8,
                  color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.3))
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(iconSize * 0.014)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: cx, y: cy))
    ctx.addLine(to: needleTip)
    ctx.strokePath()
    ctx.restoreGState()

    // ── 6. Center dot ──

    let dotRadius = iconSize * 0.035
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4,
                  color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.2))
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: cx - dotRadius, y: cy - dotRadius,
                                width: dotRadius * 2, height: dotRadius * 2))
    ctx.restoreGState()

    // Inner dot accent
    let innerDot = dotRadius * 0.45
    ctx.setFillColor(CGColor(srgbRed: 0.00, green: 0.62, blue: 0.73, alpha: 1.0))
    ctx.fillEllipse(in: CGRect(x: cx - innerDot, y: cy - innerDot,
                                width: innerDot * 2, height: innerDot * 2))

    // ── 7. "M" label below center ──

    let fontSize = iconSize * 0.11
    let font = CTFontCreateWithName("SF Pro Display Bold" as CFString, fontSize, nil)
    let attrString = CFAttributedStringCreateMutable(nil, 0)!
    CFAttributedStringReplaceString(attrString, CFRange(location: 0, length: 0), "M" as CFString)
    CFAttributedStringSetAttribute(attrString, CFRange(location: 0, length: 1),
                                   kCTFontAttributeName, font)
    let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.85)
    CFAttributedStringSetAttribute(attrString, CFRange(location: 0, length: 1),
                                   kCTForegroundColorAttributeName, white)

    let line = CTLineCreateWithAttributedString(attrString)
    let textBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)

    ctx.saveGState()
    ctx.textPosition = CGPoint(
        x: cx - textBounds.width / 2 - textBounds.origin.x,
        y: cy - gaugeRadius * 0.52 - textBounds.height / 2
    )
    CTLineDraw(line, ctx)
    ctx.restoreGState()

    // ── Save ──

    guard let cgImage = ctx.makeImage() else {
        print("Failed to create image")
        return
    }

    let nsImage = NSBitmapImageRep(cgImage: cgImage)
    guard let pngData = nsImage.representation(using: .png, properties: [:]) else {
        print("Failed to create PNG")
        return
    }

    let url = URL(fileURLWithPath: outputPath)
    try! pngData.write(to: url)
    print("Saved \(outputPath) (\(size)x\(size))")
}

generateIcon()
