#!/bin/bash
set -euo pipefail
dest="${1:-build}"
mkdir -p "$dest"
dest="$(cd "$dest" && pwd)"
cd "$(dirname "$0")"
target="arm64-apple-macosx14.0"
out="$dest/GIGABYTE Control Center.app"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/GIGABYTE Control Center.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc -O Icon.swift -o "$tmp/icon"
"$tmp/icon" "$tmp/Panel.icns" "$tmp/Display.png"
cp "$tmp/Panel.icns" "$tmp/Display.png" "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
if [[ -n "${PANEL_FONT_DIRECTORY:-}" ]]; then
  plutil -insert LocalFontDirectory -string "$PANEL_FONT_DIRECTORY" "$app/Contents/Info.plist"
fi
xcrun clang -O2 -Wall -Wextra -target "$target" -c ScreenDDC.c -o "$tmp/ddc.o"
xcrun swiftc -swift-version 5 -target "$target" -O -whole-module-optimization -import-objc-header ScreenDDC.h -framework IOKit -framework CoreFoundation Language.swift Monitor.swift Controller.swift DisplayModes.swift Theme.swift Controls.swift Layout.swift Panes.swift Additional.swift DesktopPane.swift App.swift "$tmp/ddc.o" -o "$app/Contents/MacOS/DisplayPanel"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto "$app" "$out"
codesign --verify --deep --strict "$out"
echo "$out"
