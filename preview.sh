#!/bin/bash
# Rebuild README plates and inspect individual views without accessing a monitor.
set -euo pipefail
dest="${1:-build/previews}"
language="${2:-en}"
case "$language" in en|zh-Hans) ;; *) echo "Choose en or zh-Hans" >&2; exit 2;; esac
mkdir -p "$dest"
dest="$(cd "$dest" && pwd)"
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Preview.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
plutil -replace CFBundleIdentifier -string "local.displaypanel.preview" "$app/Info.plist"
if [[ -n "${PANEL_FONT_DIRECTORY:-}" ]]; then
  plutil -insert LocalFontDirectory -string "$PANEL_FONT_DIRECTORY" "$app/Info.plist"
fi
xcrun swiftc -O Icon.swift -o "$tmp/icon"
"$tmp/icon" "$tmp/Panel.icns" "$app/Resources/Display.png"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 Language.swift Monitor.swift MockDDC.swift \
  Controller.swift DisplayModes.swift Theme.swift Controls.swift Layout.swift Panes.swift Additional.swift \
  DesktopPane.swift Tools/Previews.swift Tools/Gallery.swift -o "$app/MacOS/DisplayPanel"
"$app/MacOS/DisplayPanel" "$dest" "$language"
