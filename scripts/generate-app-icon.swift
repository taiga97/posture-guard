import AppKit
import Foundation

/// 猫背レーダー (Posture Radar) 用のアプリアイコン (.iconset) を生成するスクリプト
/// Resources/AppIconSource.png (または第1引数で指定した画像) を macOS スクワークルに整形する
func loadSourceImage(at url: URL) -> CGImage {
    guard let img = NSImage(contentsOf: url),
          let cgImg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fputs("Failed to load source image: \(url.path)\n", stderr)
        exit(1)
    }
    return cgImg
}

func drawAppIcon(size: Int, source: CGImage) -> Data {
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

    // Soft outer drop shadow on transparent macOS icon canvas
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

    // Clip source artwork (aspect-fill) inside macOS squircle
    cg.saveGState()
    cg.addPath(bgPath)
    cg.clip()
    let imgW = CGFloat(source.width)
    let imgH = CGFloat(source.height)
    let scale = max(rect.width / imgW, rect.height / imgH)
    let drawW = imgW * scale
    let drawH = imgH * scale
    let drawX = rect.midX - drawW * 0.5
    let drawY = rect.midY - drawH * 0.5
    cg.interpolationQuality = .high
    cg.draw(source, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))
    cg.restoreGState()

    // Subtle inner rim highlight
    cg.saveGState()
    cg.addPath(bgPath)
    cg.clip()
    cg.addPath(bgPath.copy(strokingWithWidth: s * 0.007, lineCap: .round, lineJoin: .round, miterLimit: 1))
    cg.setFillColor(CGColor(gray: 1.0, alpha: 0.16))
    cg.fillPath()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: swift generate-app-icon.swift [source-image-path] <output-iconset-dir>\n", stderr)
    exit(1)
}

let sourceURL: URL
let outDir: URL
if args.count >= 3 {
    sourceURL = URL(fileURLWithPath: args[1])
    outDir = URL(fileURLWithPath: args[2])
} else {
    let scriptURL = URL(fileURLWithPath: args[0]).standardizedFileURL
    let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
    sourceURL = rootURL.appendingPathComponent("Resources/AppIconSource.png")
    outDir = URL(fileURLWithPath: args[1])
}

let sourceImage = loadSourceImage(at: sourceURL)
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
    try drawAppIcon(size: px, source: sourceImage).write(to: outDir.appendingPathComponent(name))
}
