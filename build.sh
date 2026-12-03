#!/bin/zsh
set -e
cd "$(dirname "$0")"
APP="Mini Spotify Player.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
# Universal binary (Apple Silicon + Intel), runs on macOS 12 Monterey and later
swiftc -O -target arm64-apple-macos12  main.swift -o /tmp/MiniPlayer-arm64
swiftc -O -target x86_64-apple-macos12 main.swift -o /tmp/MiniPlayer-x86_64
lipo -create /tmp/MiniPlayer-arm64 /tmp/MiniPlayer-x86_64 -output "$APP/Contents/MacOS/MiniPlayer"
rm -f /tmp/MiniPlayer-arm64 /tmp/MiniPlayer-x86_64
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Mini Spotify Player</string>
  <key>CFBundleDisplayName</key><string>Mini Spotify Player</string>
  <key>CFBundleIdentifier</key><string>local.miniplayer.spotify</string>
  <key>CFBundleExecutable</key><string>MiniPlayer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Mini Spotify Player controls Spotify playback.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
