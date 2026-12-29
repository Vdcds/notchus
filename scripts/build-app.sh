#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/Notchus.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "▸ Building Notchus (release)..."
cd "$ROOT_DIR"

# CommandLineTools macOS 27.3 SDK requires Xcode's SwiftUIMacros plugin; fall back to MacOSX26.5.sdk when Xcode is absent.
SDK_ENV=()
if [[ ! -d "/Applications/Xcode.app" && -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
  export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  echo "  Using SDK: $SDKROOT"
fi

swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/Notchus"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "✗ Compiled binary not found at $BIN_PATH"
  exit 1
fi

echo "▸ Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/Notchus"
chmod +x "$MACOS_DIR/Notchus"

if [[ -d "$ROOT_DIR/Resources/MiniCDS" ]]; then
  cp -R "$ROOT_DIR/Resources/MiniCDS" "$RESOURCES_DIR/MiniCDS"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Notchus</string>
    <key>CFBundleExecutable</key>
    <string>Notchus</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>dev.betterdev.notchus</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Notchus</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.11</string>
    <key>CFBundleVersion</key>
    <string>111</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Notchus lists large downloads and moves only files you confirm to the Trash.</string>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Notchus previews screenshots on your Desktop and moves only those you confirm to the Trash.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Notchus previews screenshots in Documents and moves only those you confirm to the Trash.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Notchus uses Automation to read the current song or YouTube video and artwork from Spotify, Music, and your browser.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>Notchus uses the microphone for global voice dictation.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Notchus uses on-device speech recognition to transcribe your voice into your active cursor and show live dictation in the notch.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Notchus shows upcoming calendar meetings and one-click Join links right in the notch.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Notchus shows upcoming calendar meetings and one-click Join links right in the notch.</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

# Generate sleek macOS squircle icon (.icns)
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" << 'SWIFT_ICON'
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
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
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Background squircle
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colors = [
        NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.14, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.03, green: 0.03, blue: 0.04, alpha: 1).cgColor
    ] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: s/2, y: s), end: CGPoint(x: s/2, y: 0), options: [])

    // Top notch pill emblem
    let pillW = rect.width * 0.62
    let pillH = rect.height * 0.22
    let pillRect = CGRect(x: (s - pillW)/2, y: rect.maxY - pillH - rect.height * 0.14, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH/2, cornerHeight: pillH/2, transform: nil)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.addPath(pillPath)
    ctx.fillPath()

    ctx.setStrokeColor(NSColor(calibratedWhite: 1, alpha: 0.22).cgColor)
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.addPath(pillPath)
    ctx.strokePath()

    // Glowing emerald & blue indicator dots inside the notch pill
    let dotR = pillH * 0.22
    ctx.setFillColor(NSColor(calibratedRed: 0.19, green: 0.82, blue: 0.35, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: pillRect.minX + pillH * 0.38, y: pillRect.midY - dotR, width: dotR * 2, height: dotR * 2))

    ctx.setFillColor(NSColor(calibratedRed: 0.04, green: 0.52, blue: 1.0, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: pillRect.maxX - pillH * 0.38 - dotR * 2, y: pillRect.midY - dotR, width: dotR * 2, height: dotR * 2))

    // Subtle bento cards underneath
    let cardY = rect.minY + rect.height * 0.20
    let cardH = rect.height * 0.32
    let gap = rect.width * 0.06
    let cardW = (rect.width * 0.72 - gap) / 2
    let leftX = (s - (cardW * 2 + gap)) / 2
    for i in 0..<2 {
        let cx = leftX + CGFloat(i) * (cardW + gap)
        let cr = CGRect(x: cx, y: cardY, width: cardW, height: cardH)
        let cp = CGPath(roundedRect: cr, cornerWidth: s * 0.05, cornerHeight: s * 0.05, transform: nil)
        ctx.setFillColor(NSColor(calibratedWhite: 1, alpha: 0.09).cgColor)
        ctx.addPath(cp)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(calibratedWhite: 1, alpha: 0.14).cgColor)
        ctx.setLineWidth(max(1, s * 0.008))
        ctx.addPath(cp)
        ctx.strokePath()
    }

    ctx.restoreGState()

    // Crisp rim
    ctx.setStrokeColor(NSColor(calibratedWhite: 1, alpha: 0.18).cgColor)
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.addPath(bgPath)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (sz, name) in sizes {
    if let data = renderIcon(size: sz) {
        try? data.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
    }
}
SWIFT_ICON

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "▸ Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "✓ Built $APP_BUNDLE"
echo "  Run with: open \"$APP_BUNDLE\""
