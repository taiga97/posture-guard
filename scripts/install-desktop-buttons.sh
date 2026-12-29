#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TARGET_APP="${ROOT_DIR}/dist/PostureGuard.app"
DESKTOP_DIR="${HOME}/Desktop"
START_APP="${DESKTOP_DIR}/PostureGuard-起動.app"
STOP_APP="${DESKTOP_DIR}/PostureGuard-停止.app"

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
    FORCE=1
fi

for dest in "${START_APP}" "${STOP_APP}"; do
    if [[ -e "${dest}" && "${FORCE}" -ne 1 ]]; then
        echo "Already exists: ${dest}" >&2
        echo "Pass --force to replace existing PostureGuard desktop buttons." >&2
        exit 1
    fi
done

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

cat > "${WORK_DIR}/start.applescript" <<EOF
on run
    set installedAppPath to "/Applications/PostureGuard.app"
    set fallbackAppPath to "${TARGET_APP}"
    try
        set isInstalled to (do shell script "test -d " & quoted form of installedAppPath & " && echo 1 || echo 0")
        if isInstalled is "1" then
            do shell script "/usr/bin/open " & quoted form of installedAppPath
        else
            do shell script "test -d " & quoted form of fallbackAppPath
            do shell script "/usr/bin/open " & quoted form of fallbackAppPath
        end if
    on error
        display alert "Posture Guard が見つかりません" message "先に /Applications へ配置するか、ビルドを実行してください: ${ROOT_DIR}/scripts/build-app.sh" as warning
    end try
end run
EOF

cat > "${WORK_DIR}/stop.applescript" <<'EOF'
on run
    set wasRunning to (do shell script "/usr/bin/pgrep -x PostureGuard >/dev/null 2>&1 && echo 1 || echo 0")
    if wasRunning is "1" then
        do shell script "/usr/bin/pkill -TERM -x PostureGuard || true"
        display notification "姿勢監視を停止しました" with title "Posture Guard"
    else
        display notification "Posture Guard はすでに停止しています" with title "Posture Guard"
    end if
end run
EOF

cat > "${WORK_DIR}/make_icons.swift" <<'EOF'
import AppKit
import Foundation

func drawIcon(size: Int, isStart: Bool) -> Data {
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
    let margin = s * 0.08
    let rect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let radius = rect.width * 0.225

    // Drop shadow
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.02),
        blur: s * 0.05,
        color: CGColor(gray: 0, alpha: 0.28)
    )
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    cg.addPath(bgPath)
    cg.setFillColor(CGColor(gray: 0, alpha: 1))
    cg.fillPath()
    cg.restoreGState()

    // Gradient rounded squircle background
    cg.saveGState()
    cg.addPath(bgPath)
    cg.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors: [CGColor]
    if isStart {
        colors = [
            CGColor(red: 0.20, green: 0.80, blue: 0.44, alpha: 1.0),
            CGColor(red: 0.09, green: 0.60, blue: 0.34, alpha: 1.0)
        ]
    } else {
        colors = [
            CGColor(red: 0.96, green: 0.37, blue: 0.34, alpha: 1.0),
            CGColor(red: 0.78, green: 0.18, blue: 0.20, alpha: 1.0)
        ]
    }
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0.0, 1.0])!
    cg.drawLinearGradient(
        gradient,
        start: CGPoint(x: rect.midX, y: rect.maxY),
        end: CGPoint(x: rect.midX, y: rect.minY),
        options: []
    )
    cg.restoreGState()

    // Subtle inner highlight border
    cg.saveGState()
    cg.addPath(bgPath.copy(strokingWithWidth: s * 0.012, lineCap: .round, lineJoin: .round, miterLimit: 1))
    cg.setFillColor(CGColor(gray: 1.0, alpha: 0.22))
    cg.fillPath()
    cg.restoreGState()

    // Crisp white glyph
    cg.setFillColor(CGColor(gray: 1.0, alpha: 0.96))
    if isStart {
        let cx = rect.midX + rect.width * 0.035
        let cy = rect.midY
        let triHalfH = rect.height * 0.23
        let triLeft = cx - rect.width * 0.19
        let triRight = cx + rect.width * 0.22
        let path = CGMutablePath()
        path.move(to: CGPoint(x: triLeft, y: cy + triHalfH))
        path.addLine(to: CGPoint(x: triLeft, y: cy - triHalfH))
        path.addLine(to: CGPoint(x: triRight, y: cy))
        path.closeSubpath()

        cg.saveGState()
        cg.setLineJoin(.round)
        cg.setLineWidth(rect.width * 0.045)
        cg.setStrokeColor(CGColor(gray: 1.0, alpha: 0.96))
        cg.addPath(path)
        cg.drawPath(using: .fillStroke)
        cg.restoreGState()
    } else {
        let side = rect.width * 0.36
        let stopRect = CGRect(x: rect.midX - side * 0.5, y: rect.midY - side * 0.5, width: side, height: side)
        let stopPath = CGPath(roundedRect: stopRect, cornerWidth: side * 0.18, cornerHeight: side * 0.18, transform: nil)
        cg.addPath(stopPath)
        cg.fillPath()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func writeIconset(to dir: URL, isStart: Bool) throws {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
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
        let data = drawIcon(size: px, isStart: isStart)
        try data.write(to: dir.appendingPathComponent(name))
    }
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
try writeIconset(to: outDir.appendingPathComponent("start.iconset"), isStart: true)
try writeIconset(to: outDir.appendingPathComponent("stop.iconset"), isStart: false)
EOF

echo "==> Generating custom icons..."
swift "${WORK_DIR}/make_icons.swift" "${WORK_DIR}"
iconutil -c icns "${WORK_DIR}/start.iconset" -o "${WORK_DIR}/start.icns"
iconutil -c icns "${WORK_DIR}/stop.iconset" -o "${WORK_DIR}/stop.icns"

build_applet() {
    local script_path="$1"
    local icns_path="$2"
    local bundle_id="$3"
    local display_name="$4"
    local stage_app="$5"
    local dest_app="$6"

    osacompile -o "${stage_app}" "${script_path}"
    cp "${icns_path}" "${stage_app}/Contents/Resources/applet.icns"
    rm -f "${stage_app}/Contents/Resources/Assets.car"

    /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile applet" "${stage_app}/Contents/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string applet" "${stage_app}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier ${bundle_id}" "${stage_app}/Contents/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string ${bundle_id}" "${stage_app}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName ${display_name}" "${stage_app}/Contents/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string ${display_name}" "${stage_app}/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :LSUIElement true" "${stage_app}/Contents/Info.plist" 2>/dev/null \
        || /usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "${stage_app}/Contents/Info.plist"

    codesign --force --deep --sign - --identifier "${bundle_id}" "${stage_app}"
    codesign --verify --deep --strict "${stage_app}"

    if [[ -e "${dest_app}" ]]; then
        rm -rf "${dest_app}"
    fi
    cp -R "${stage_app}" "${dest_app}"
    codesign --verify --deep --strict "${dest_app}"
    touch "${dest_app}"
}

echo "==> Installing desktop buttons..."
build_applet \
    "${WORK_DIR}/start.applescript" \
    "${WORK_DIR}/start.icns" \
    "com.local.posture-guard.launcher" \
    "PostureGuard 起動" \
    "${WORK_DIR}/PostureGuard-起動.app" \
    "${START_APP}"

build_applet \
    "${WORK_DIR}/stop.applescript" \
    "${WORK_DIR}/stop.icns" \
    "com.local.posture-guard.stopper" \
    "PostureGuard 停止" \
    "${WORK_DIR}/PostureGuard-停止.app" \
    "${STOP_APP}"

echo ""
echo "Installed:"
echo "  ${START_APP}"
echo "  ${STOP_APP}"
