#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=0.1.0-beta.2
app="dist/AutoCorrect Mac.app"
swift build -c release --arch arm64
bin="$(swift build -c release --arch arm64 --show-bin-path)"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$bin/AutoCorrectMac" "$app/Contents/MacOS/AutoCorrectMac"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>AutoCorrectMac</string>
<key>CFBundleIdentifier</key><string>io.github.fabiannavarroo.AutoCorrectMac</string>
<key>CFBundleName</key><string>AutoCorrect Mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto --noextattr --norsrc -c -k --keepParent "$app" "dist/AutoCorrect-Mac-$version-arm64.zip"
