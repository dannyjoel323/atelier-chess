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

# Generate clean gallery AppIcon.icns
ICONSET="/tmp/AtelierChess.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"

swift - << 'SWIFT'
import AppKit

let sizes = [16, 32, 128, 256, 512, 1024]
let outDir = "/tmp/AtelierChess.iconset"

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

    let path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: s, height: s), cornerWidth: s * 0.22, cornerHeight: s * 0.22, transform: nil)
    ctx.addPath(path)
    ctx.clip()

    // 2x2 gallery board icon
    ctx.setFillColor(NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
    ctx.setFillColor(NSColor(calibratedRed: 0.086, green: 0.086, blue: 0.082, alpha: 1).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: s * 0.5, height: s * 0.5))
    ctx.fill(CGRect(x: s * 0.5, y: s * 0.5, width: s * 0.5, height: s * 0.5))

    // Overhead white piece disc in center
    let r = s * 0.23
    let c = CGPoint(x: s * 0.5, y: s * 0.5)
    ctx.setShadow(offset: CGSize(width: s * 0.02, height: -s * 0.03), blur: s * 0.06, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.setFillColor(NSColor(calibratedRed: 0.95, green: 0.92, blue: 0.85, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))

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
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP"
echo "Bundled & signed: $APP"
