#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="dist/Market Pulse.app"
mkdir -p "$APP/Contents/MacOS" .build/module-cache
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx13.0" -module-cache-path "$PWD/.build/module-cache" Sources/*.swift -o "$APP/Contents/MacOS/MarketPulse"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MarketPulse</string>
<key>CFBundleIdentifier</key><string>com.marketpulse.crypto</string>
<key>CFBundleName</key><string>Market Pulse</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
xattr -cr "$APP"
codesign --force --sign - "$APP"
echo "Built: $APP"
