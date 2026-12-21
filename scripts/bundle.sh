#!/usr/bin/env bash
# Builds a release binary and wraps it in KubeKiddy.app so it launches from Finder or Spotlight.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

swift build -c release
bin="$(swift build -c release --show-bin-path)/KubeKiddy"

app="$root/build/KubeKiddy.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/KubeKiddy"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>KubeKiddy</string>
    <key>CFBundleDisplayName</key><string>KubeKiddy</string>
    <key>CFBundleIdentifier</key><string>local.kubekiddy</string>
    <key>CFBundleExecutable</key><string>KubeKiddy</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$app"
echo "$app"
