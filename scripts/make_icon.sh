#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_PNG="${ROOT_DIR}/build/sigil-icon-1024.png"
ICONSET_DIR="${ROOT_DIR}/build/Sigil.iconset"
OUT_ICNS="${ROOT_DIR}/Resources/Sigil.icns"

mkdir -p "${ROOT_DIR}/build" "${ROOT_DIR}/Resources"
rm -rf "${ICONSET_DIR}"
mkdir -p "${ICONSET_DIR}"

swift - "${OUT_PNG}" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]
let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("failed to create bitmap context")
}

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: cs, components: [r, g, b, alpha])!
}

let margin: CGFloat = 96
let side = CGFloat(size) - margin * 2
let tileRect = CGRect(x: margin, y: margin, width: side, height: side)
let tilePath = CGPath(roundedRect: tileRect, cornerWidth: 184, cornerHeight: 184, transform: nil)

ctx.addPath(tilePath)
ctx.setFillColor(rgba(0x090909))
ctx.fillPath()

ctx.addPath(tilePath)
ctx.setStrokeColor(rgba(0x8C0A17, 0.85))
ctx.setLineWidth(14)
ctx.strokePath()

ctx.setStrokeColor(rgba(0x8C0A17, 0.55))
ctx.setLineWidth(8)
let tickLen: CGFloat = 46
let inset: CGFloat = 178
let lo = inset
let hi = CGFloat(size) - inset
ctx.move(to: CGPoint(x: lo, y: lo + tickLen)); ctx.addLine(to: CGPoint(x: lo, y: lo)); ctx.addLine(to: CGPoint(x: lo + tickLen, y: lo))
ctx.move(to: CGPoint(x: hi - tickLen, y: lo)); ctx.addLine(to: CGPoint(x: hi, y: lo)); ctx.addLine(to: CGPoint(x: hi, y: lo + tickLen))
ctx.move(to: CGPoint(x: lo, y: hi - tickLen)); ctx.addLine(to: CGPoint(x: lo, y: hi)); ctx.addLine(to: CGPoint(x: lo + tickLen, y: hi))
ctx.move(to: CGPoint(x: hi - tickLen, y: hi)); ctx.addLine(to: CGPoint(x: hi, y: hi)); ctx.addLine(to: CGPoint(x: hi, y: hi - tickLen))
ctx.strokePath()

let cx = CGFloat(size) * 0.5
let cy = CGFloat(size) * 0.5
ctx.setStrokeColor(rgba(0xDC1F3A))
ctx.setLineWidth(54)
ctx.addArc(center: CGPoint(x: cx, y: cy), radius: 224, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

ctx.setStrokeColor(rgba(0x8C0A17, 0.7))
ctx.setLineWidth(10)
ctx.addArc(center: CGPoint(x: cx, y: cy), radius: 138, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

ctx.setFillColor(rgba(0xDC1F3A))
ctx.addArc(center: CGPoint(x: cx, y: cy), radius: 74, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.fillPath()

guard let img = ctx.makeImage() else {
    fatalError("failed to render CGImage")
}
let rep = NSBitmapImageRep(cgImage: img)
guard let data = rep.representation(using: .png, properties: [:]) else {
    fatalError("failed to encode PNG")
}
try data.write(to: URL(fileURLWithPath: outPath))
SWIFT

make_size() {
    local px="$1"
    local name="$2"
    sips -z "${px}" "${px}" "${OUT_PNG}" --out "${ICONSET_DIR}/${name}" >/dev/null
}

make_size 16 icon_16x16.png
make_size 32 icon_16x16@2x.png
make_size 32 icon_32x32.png
make_size 64 icon_32x32@2x.png
make_size 128 icon_128x128.png
make_size 256 icon_128x128@2x.png
make_size 256 icon_256x256.png
make_size 512 icon_256x256@2x.png
make_size 512 icon_512x512.png
cp "${OUT_PNG}" "${ICONSET_DIR}/icon_512x512@2x.png"

iconutil -c icns "${ICONSET_DIR}" -o "${OUT_ICNS}"
rm -rf "${ICONSET_DIR}"
echo "ok: generated ${OUT_ICNS} (source: ${OUT_PNG})"
