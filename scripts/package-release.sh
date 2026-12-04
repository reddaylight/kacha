#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.1.0}"
VERSION="${VERSION#v}"
ARCH="$(uname -m)"
DIST_DIR="$ROOT_DIR/dist"
RELEASE_DIR="$DIST_DIR/release"

"$ROOT_DIR/scripts/build-app.sh" release

rm -rf "$RELEASE_DIR"
mkdir -p "$RELEASE_DIR"

ZIP_NAME="Kacha-${VERSION}-${ARCH}-mac.zip"
DMG_NAME="Kacha-${VERSION}-${ARCH}.dmg"

echo "==> Creating ${ZIP_NAME}..."
ditto -c -k --sequesterRsrc --keepParent "$DIST_DIR/Kacha.app" "$RELEASE_DIR/$ZIP_NAME"

echo "==> Creating ${DMG_NAME}..."
DMG_STAGE="/tmp/kacha-dmg-stage-$$"
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
cp -R "$DIST_DIR/Kacha.app" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
  -volname "Kacha ${VERSION}" \
  -srcfolder "$DMG_STAGE" \
  -ov \
  -format UDZO \
  "$RELEASE_DIR/$DMG_NAME" >/dev/null
rm -rf "$DMG_STAGE"

echo "==> Generating SHA256SUMS.txt..."
(
  cd "$RELEASE_DIR"
  shasum -a 256 "$ZIP_NAME" "$DMG_NAME" > SHA256SUMS.txt
)

echo "✅ Release artifacts ready in $RELEASE_DIR:"
ls -lh "$RELEASE_DIR"
cat "$RELEASE_DIR/SHA256SUMS.txt"
