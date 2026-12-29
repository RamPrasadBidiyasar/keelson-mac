#!/bin/bash
# Builds Keelson.app from Sources/ and the phone app's content (keelson-android/app/src/main/assets and its fonts),
# runs the self-test against the copied content, and installs the app into ~/Applications.
# Usage: ./build.sh            build, test and install
#        ./build.sh --no-install   build and test only
set -euo pipefail
cd "$(dirname "$0")"
ANDROID=../keelson-android/app/src/main
VERSION=1.4
OUT=build
APP="$OUT/Keelson.app"
rm -rf "$APP" "$OUT/tmp"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/fonts" "$OUT/tmp"

# The macOS 27 SDK makes SwiftUI's @State a macro whose plugin comes only with full Xcode; the 26.5 SDK of the
# Command Line Tools needs no plugin, so it is used when present.
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
SDK_FLAG=()
if [ -d "$SDK" ]; then SDK_FLAG=(-sdk "$SDK"); fi

swiftc "${SDK_FLAG[@]}" -O -swift-version 5 -target arm64-apple-macos13.0 -o "$APP/Contents/MacOS/Keelson" Sources/*.swift \
  -framework AppKit -framework SwiftUI -framework WebKit -framework UserNotifications

cp "$ANDROID/assets/bank.tsv" "$ANDROID/assets/papers.tsv" "$APP/Contents/Resources/"
cp -R "$ANDROID/assets/notes" "$APP/Contents/Resources/notes"
cp "$ANDROID/res/font/"mukta_*.ttf "$APP/Contents/Resources/fonts/"

swiftc -o "$OUT/tmp/icon" tools/icon.swift -framework AppKit
"$OUT/tmp/icon" "$OUT/tmp/icon.png"
ICONSET="$OUT/tmp/AppIcon.iconset"
mkdir "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$OUT/tmp/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$OUT/tmp/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Keelson</string>
  <key>CFBundleDisplayName</key><string>Keelson</string>
  <key>CFBundleIdentifier</key><string>local.keelson.mac</string>
  <key>CFBundleExecutable</key><string>Keelson</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.education</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

"$APP/Contents/MacOS/Keelson" --selftest

if [ "${1:-}" != "--no-install" ]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Keelson.app"
  cp -R "$APP" "$HOME/Applications/Keelson.app"
  echo "Installed: $HOME/Applications/Keelson.app"
fi
