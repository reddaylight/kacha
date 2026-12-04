#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.2.0}"
VERSION="${VERSION#v}"
ARCH_MODE="${2:-all}" # all | arm64 | x86_64 | universal
DIST_DIR="$ROOT_DIR/dist"
RELEASE_DIR="$DIST_DIR/release"

rm -rf "$RELEASE_DIR"
mkdir -p "$RELEASE_DIR"

package_variant() {
  local swift_arch="$1"
  local label="$2"
  local app_dir="$DIST_DIR/stage-${label}/Kacha.app"
  mkdir -p "$(dirname "$app_dir")"

  "$ROOT_DIR/scripts/build-app.sh" release "$swift_arch" "$VERSION" "$app_dir"

  local zip_name="Kacha-${VERSION}-${label}-mac.zip"
  local dmg_name="Kacha-${VERSION}-${label}.dmg"

  echo "==> Creating ${zip_name}..."
  ditto -c -k --sequesterRsrc --keepParent "$app_dir" "$RELEASE_DIR/$zip_name"

  echo "==> Creating ${dmg_name}..."
  local dmg_stage="/tmp/kacha-dmg-${label}-$$"
  rm -rf "$dmg_stage"
  mkdir -p "$dmg_stage"
  cp -R "$app_dir" "$dmg_stage/"
  ln -s /Applications "$dmg_stage/Applications"

  hdiutil create \
    -volname "Kacha ${VERSION}" \
    -srcfolder "$dmg_stage" \
    -ov \
    -format UDZO \
    "$RELEASE_DIR/$dmg_name" >/dev/null
  rm -rf "$dmg_stage"
}

if [[ "$ARCH_MODE" == "all" ]]; then
  package_variant "arm64" "arm64"
  package_variant "x86_64" "x64"
  package_variant "universal" "universal"
elif [[ "$ARCH_MODE" == "x86_64" ]]; then
  package_variant "x86_64" "x64"
else
  package_variant "$ARCH_MODE" "$ARCH_MODE"
fi

echo "==> Generating SHA256SUMS-mac.txt..."
(
  cd "$RELEASE_DIR"
  shasum -a 256 Kacha-*.zip Kacha-*.dmg > SHA256SUMS-mac.txt
)

echo "✅ macOS Release artifacts ready in $RELEASE_DIR:"
ls -lh "$RELEASE_DIR"
