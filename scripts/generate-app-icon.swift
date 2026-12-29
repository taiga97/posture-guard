import AppKit
import Foundation

/// Posture Guard 用のアプリアイコン (.iconset) を生成するスクリプト
func drawAppIcon(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    let s = CGFloat(size)
    let margin = s * 0.085
    let rect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let radius = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft outer drop shadow
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.022),
        blur: s * 0.048,
        color: CGColor(gray: 0, alpha: 0.26)
    )
    cg.addPath(bgPath)
    cg.setFillColor(CGColor(gray: 0, alpha: 1))
    cg.fillPath()
    cg.restoreGState()

    // Deep teal -> emerald-blue gradient background
    cg.saveGState()
    cg.addPath(bgPath)
    cg.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.09, green: 0.67, blue: 0.62, alpha: 1.0),
        CGColor(red: 0.05, green: 0.42, blue: 0.56, alpha: 1.0),
        CGColor(red: 0.04, green: 0.28, blue: 0.44, alpha: 1.0)
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    cg.drawLinearGradient(
        gradient,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: []
    )

    // Subtle radial top glow
    let glowColors = [
        CGColor(red: 0.55, green: 0.98, blue: 0.88, alpha: 0.24),
        CGColor(red: 0.55, green: 0.98, blue: 0.88, alpha: 0.0)
    ] as CFArray
    let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
    cg.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.16),
        startRadius: 0,
        endCenter: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.16),
        endRadius: rect.width * 0.68,
        options: []
    )
    cg.restoreGState()

    // Subtle inner highlight border
    cg.saveGState()
    cg.addPath(bgPath.copy(strokingWithWidth: s * 0.011, lineCap: .round, lineJoin: .round, miterLimit: 1))
    cg.setFillColor(CGColor(gray: 1.0, alpha: 0.24))
    cg.fillPath()
    cg.restoreGState()

    // Protective ring arc (focus / guard motif)
    let cx = rect.midX
    let cy = rect.midY
    let ringR = rect.width * 0.315
    cg.saveGState()
    cg.setLineCap(.round)
    cg.setLineWidth(rect.width * 0.048)
    cg.setStrokeColor(CGColor(gray: 1.0, alpha: 0.30))
    cg.addArc(center: CGPoint(x: cx, y: cy), radius: ringR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    cg.strokePath()

    // Bright upper alignment arc (upright posture indicator)
    cg.setStrokeColor(CGColor(gray: 1.0, alpha: 0.92))
    cg.addArc(
        center: CGPoint(x: cx, y: cy),
        radius: ringR,
        startAngle: .pi * 0.18,
        endAngle: .pi * 0.82,
        clockwise: false
    )
    cg.strokePath()
    cg.restoreGState()

    // Upright posture figure (head + shoulders + straight spine)
    cg.saveGState()
    cg.setFillColor(CGColor(gray: 1.0, alpha: 0.97))
    cg.setStrokeColor(CGColor(gray: 1.0, alpha: 0.97))
    cg.setLineCap(.round)
    cg.setLineJoin(.round)

    // Head circle
    let headR = rect.width * 0.092
    let headCenter = CGPoint(x: cx, y: cy + rect.height * 0.115)
    cg.addArc(center: headCenter, radius: headR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    cg.fillPath()

    // Shoulders arc / upper torso
    let shoulderPath = CGMutablePath()
    let leftShoulder = CGPoint(x: cx - rect.width * 0.195, y: cy - rect.height * 0.095)
    let rightShoulder = CGPoint(x: cx + rect.width * 0.195, y: cy - rect.height * 0.095)
    shoulderPath.move(to: leftShoulder)
    shoulderPath.addQuadCurve(
        to: rightShoulder,
        control: CGPoint(x: cx, y: cy + rect.height * 0.028)
    )
    cg.setLineWidth(rect.width * 0.072)
    cg.addPath(shoulderPath)
    cg.strokePath()

    // Straight vertical spine accent down to lower ring
    cg.setLineWidth(rect.width * 0.068)
    cg.move(to: CGPoint(x: cx, y: cy - rect.height * 0.035))
    cg.addLine(to: CGPoint(x: cx, y: cy - rect.height * 0.215))
    cg.strokePath()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate-app-icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    try drawAppIcon(size: px).write(to: outDir.appendingPathComponent(name))
}
