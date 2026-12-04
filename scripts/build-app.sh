#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Kacha"
DIST_DIR="$ROOT_DIR/dist"
BUILD_CONFIG="${1:-release}"
TARGET_ARCH="${2:-$(uname -m)}" # arm64 | x86_64 | universal
VERSION="${3:-0.2.0}"
VERSION="${VERSION#v}"

APP_BUNDLE="${4:-$DIST_DIR/$APP_NAME.app}"

export CLANG_MODULE_CACHE_PATH="/tmp/kacha-clang-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" /tmp/kacha-swift-cache /tmp/kacha-spm-cache

build_arch() {
  local arch="$1"
  echo "==> Building Kacha ($BUILD_CONFIG / $arch)..."
  swift build \
    -c "$BUILD_CONFIG" \
    --arch "$arch" \
    --scratch-path "$ROOT_DIR/.build-${arch}" \
    --disable-sandbox \
    --cache-path /tmp/kacha-spm-cache \
    -Xswiftc -module-cache-path -Xswiftc /tmp/kacha-swift-cache
}

resolve_bin() {
  local arch="$1"
  local scratch="$ROOT_DIR/.build-${arch}"
  local candidate="$scratch/${arch}-apple-macosx/${BUILD_CONFIG}/KachaApp"
  if [[ -f "$candidate" ]]; then
    echo "$candidate"
    return
  fi
  candidate="$scratch/${BUILD_CONFIG}/KachaApp"
  if [[ -f "$candidate" ]]; then
    echo "$candidate"
    return
  fi
  find "$scratch" -type f -name "KachaApp" -path "*/${BUILD_CONFIG}/*" | head -n 1
}

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

if [[ "$TARGET_ARCH" == "universal" ]]; then
  build_arch "arm64"
  BIN_ARM64="$(resolve_bin arm64)"
  build_arch "x86_64"
  BIN_X64="$(resolve_bin x86_64)"
  echo "==> Merging Universal2 binary (arm64 + x86_64)..."
  lipo -create "$BIN_ARM64" "$BIN_X64" -output "$APP_BUNDLE/Contents/MacOS/Kacha"
else
  build_arch "$TARGET_ARCH"
  BIN_PATH="$(resolve_bin "$TARGET_ARCH")"
  cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/Kacha"
fi

chmod +x "$APP_BUNDLE/Contents/MacOS/Kacha"
lipo -info "$APP_BUNDLE/Contents/MacOS/Kacha" || true

# Generate crisp macOS app icon (.icns) directly using CoreGraphics + standard Apple ICNS container
swift -module-cache-path /tmp/kacha-swift-cache -e '
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let icnsPath = CommandLine.arguments[1]
let entries: [(String, Int)] = [
    ("icp4", 16), ("icp5", 32), ("icp6", 64),
    ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
    ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512)
]

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
var body = Data()

for (chunkType, px) in entries {
    let f = CGFloat(px)
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let rect = CGRect(x: f * 0.06, y: f * 0.06, width: f * 0.88, height: f * 0.88)
    let radius = f * 0.21
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let colors = [
        CGColor(srgbRed: 0.31, green: 0.27, blue: 0.90, alpha: 1),
        CGColor(srgbRed: 0.55, green: 0.36, blue: 0.96, alpha: 1),
        CGColor(srgbRed: 0.02, green: 0.71, blue: 0.83, alpha: 1)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.52, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: f), end: CGPoint(x: f, y: 0), options: [])
    }
    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.setLineWidth(max(1.5, f * 0.048))
    ctx.setLineCap(.round)
    let m = f * 0.24
    let arm = f * 0.14
    let corners: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (m, m, 1, 1), (f - m, m, -1, 1), (m, f - m, 1, -1), (f - m, f - m, -1, -1)
    ]
    for (cx, cy, dx, dy) in corners {
        ctx.beginPath()
        ctx.move(to: CGPoint(x: cx + dx * arm, y: cy))
        ctx.addLine(to: CGPoint(x: cx, y: cy))
        ctx.addLine(to: CGPoint(x: cx, y: cy + dy * arm))
        ctx.strokePath()
    }

    let r = f * 0.15
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
    ctx.fillEllipse(in: CGRect(x: f * 0.5 - r, y: f * 0.5 - r, width: r * 2, height: r * 2))
    let r2 = f * 0.068
    ctx.setFillColor(CGColor(srgbRed: 0.31, green: 0.27, blue: 0.90, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: f * 0.5 - r2, y: f * 0.5 - r2, width: r2 * 2, height: r2 * 2))

    if let img = ctx.makeImage() {
        let pngData = NSMutableData()
        if let dest = CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            if CGImageDestinationFinalize(dest) {
                let bytes = pngData as Data
                body.append(contentsOf: chunkType.utf8)
                var chunkLen = UInt32(bytes.count + 8).bigEndian
                withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
                body.append(bytes)
            }
        }
    }
}

var icns = Data("icns".utf8)
var totalLen = UInt32(body.count + 8).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(body)
try icns.write(to: URL(fileURLWithPath: icnsPath))
' "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

cat > "$APP_BUNDLE/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>Kacha</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>org.kacha.screenshot</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Kacha</string>
    <key>CFBundleDisplayName</key>
    <string>Kacha 咔嚓</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSScreenCaptureUsageDescription</key>
    <string>Kacha 需要屏幕录制权限以实现高清截屏、智能窗口吸附、滚动长截图与区域录屏。</string>
    <key>NSCameraUsageDescription</key>
    <string>Kacha 在您开启录屏「摄像头画中画」功能时需要使用摄像头。</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

echo "✅ Built successfully ($TARGET_ARCH): $APP_BUNDLE"
