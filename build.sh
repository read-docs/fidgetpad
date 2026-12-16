#!/usr/bin/env bash
# Builds build/FidgetPad.app from source. Needs only the Swift toolchain
# (Xcode or the Command Line Tools); no Xcode project involved.
#
#   ./build.sh            release build → build/FidgetPad.app
#   ./build.sh --zip      also writes build/FidgetPad-<version>.zip for a GitHub release
#   ./build.sh --dmg      also writes build/FidgetPad-<version>.dmg (drag-to-Applications installer)
#   ./build.sh --run      build, then (re)launch the app
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-0.2.0}"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
APP="build/FidgetPad.app"

echo "→ swift build (release)"
swift build -c release --arch arm64 --arch x86_64 2>&1 | grep -v "ld: warning: search path" || true
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/FidgetPad"
[[ -x "$BIN" ]] || { echo "build failed: $BIN missing"; exit 1; }

echo "→ assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/FidgetPad"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "→ ad-hoc signing"
codesign --force --deep --sign - --timestamp=none "$APP"
codesign --verify --strict "$APP"

for arg in "$@"; do
  case "$arg" in
    --zip)
      ZIP="build/FidgetPad-$VERSION.zip"
      rm -f "$ZIP"
      ditto -c -k --keepParent "$APP" "$ZIP"
      echo "→ $ZIP"
      ;;
    --dmg)
      DMG="build/FidgetPad-$VERSION.dmg"
      STAGE="build/dmg"
      rm -rf "$STAGE" "$DMG"
      mkdir -p "$STAGE"
      cp -R "$APP" "$STAGE/"
      ln -s /Applications "$STAGE/Applications"
      hdiutil create -volname "FidgetPad" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
      rm -rf "$STAGE"
      echo "→ $DMG"
      ;;
    --run)
      pkill -x FidgetPad 2>/dev/null || true
      sleep 0.3
      open "$APP"
      ;;
  esac
done
echo "✓ $APP"
