#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/Atelier Chess.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
SF_SRC="$ROOT/Vendor/stockfish"

cd "$ROOT"
swift build -c release

rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES/stockfish"

cp "$ROOT/.build/release/AtelierChess" "$MACOS/AtelierChess"
chmod +x "$MACOS/AtelierChess"

# Bundle lightweight 1.8MB Stockfish 19 NNUE inside Resources/stockfish/ with exact filename match
cp "$SF_SRC/stockfish-19-lite-single.js" "$RESOURCES/stockfish/stockfish-19-lite-single.js"
cp "$SF_SRC/stockfish-19-lite-single.wasm" "$RESOURCES/stockfish/stockfish-19-lite-single.wasm"
cp "$SF_SRC/COPYING.txt" "$RESOURCES/stockfish/COPYING.txt"

# Blender-rendered Y2K piece sprites (see scripts/blender/render_all.sh) + Artlist arcade music
cp -R "$ROOT/Assets/Pieces" "$RESOURCES/Pieces"
cp -R "$ROOT/Assets/Audio" "$RESOURCES/Audio"

# Generate clean gallery AppIcon.icns
ICONSET="/tmp/AtelierChess.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"

KING_PNG="$ROOT/Assets/Pieces/chrome/wk.png" swift - << 'SWIFT'
import AppKit

let sizes = [16, 32, 128, 256, 512, 1024]
let outDir = "/tmp/AtelierChess.iconset"
let king = NSImage(contentsOfFile: ProcessInfo.processInfo.environment["KING_PNG"] ?? "")

for px in sizes {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(px)
    let inset = s * 0.09
    let tile = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)

    let path = CGPath(roundedRect: tile, cornerWidth: tile.width * 0.23, cornerHeight: tile.width * 0.23, transform: nil)
    ctx.addPath(path)
    ctx.clip()

    // Y2K sky: deep indigo -> magenta, with a cyan/pink checker floor
    let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(calibratedRed: 0.42, green: 0.08, blue: 0.48, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.05, green: 0.03, blue: 0.13, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])
    let cell = tile.width / 6
    for r in 0..<2 {
        for c in 0..<6 where (r + c) % 2 == 0 {
            ctx.setFillColor(NSColor(calibratedRed: 0.37, green: 0.95, blue: 1.0, alpha: 0.55).cgColor)
            ctx.fill(CGRect(x: tile.minX + CGFloat(c) * cell, y: tile.minY + CGFloat(r) * cell * 0.7, width: cell, height: cell * 0.7))
        }
    }
    // Glow
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(calibratedRed: 1, green: 0.31, blue: 0.85, alpha: 0.8).cgColor,
        NSColor(calibratedRed: 1, green: 0.31, blue: 0.85, alpha: 0).cgColor,
    ] as CFArray, locations: [0, 1])!
    let gc = CGPoint(x: tile.midX, y: tile.midY + tile.height * 0.05)
    ctx.drawRadialGradient(glow, startCenter: gc, startRadius: 0, endCenter: gc, endRadius: tile.width * 0.48, options: [])

    if let king {
        let h = tile.height * 1.25
        let w = h * king.size.width / king.size.height
        king.draw(in: CGRect(x: tile.midX - w / 2, y: tile.minY - h * 0.18, width: w, height: h))
    }
    // Gloss
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    ctx.fillEllipse(in: CGRect(x: tile.minX - tile.width * 0.2, y: tile.midY + tile.height * 0.18, width: tile.width * 1.4, height: tile.height * 0.7))

    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        if px <= 512 {
            try? png.write(to: URL(fileURLWithPath: "\(outDir)/icon_\(px)x\(px).png"))
        }
        if px >= 32 {
            let half = px / 2
            try? png.write(to: URL(fileURLWithPath: "\(outDir)/icon_\(half)x\(half)@2x.png"))
        }
    }
}
SWIFT

iconutil -c icns "$ICONSET" -o "$RESOURCES/AppIcon.icns"
rm -rf "$ICONSET"

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>AtelierChess</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.atelier.chess</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Atelier Chess</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>2.0</string>
  <key>CFBundleVersion</key>
  <string>2</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP"
echo "Bundled & signed: $APP"
