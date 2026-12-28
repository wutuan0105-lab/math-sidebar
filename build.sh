#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/MathSidebar.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/MathKeyboard"
swiftc -O -target arm64-apple-macosx15.7 Sources/main.swift -framework Cocoa -framework WebKit -framework Carbon -o "$app/Contents/MacOS/MathSidebar"
cp -R Resources/. "$app/Contents/Resources/MathKeyboard/"
cp Assets/MathSidebar.icns "$app/Contents/Resources/MathSidebar.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MathSidebar</string>
<key>CFBundleIdentifier</key><string>local.mathsidebar.app</string>
<key>CFBundleIconFile</key><string>MathSidebar</string>
<key>CFBundleName</key><string>数学侧边栏</string>
<key>CFBundleDisplayName</key><string>数学侧边栏</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>15.7</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$app"
echo "Built: $app"
