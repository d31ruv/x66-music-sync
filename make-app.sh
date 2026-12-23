#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"

VERSION="1.3.0"
swift build -c release --arch arm64 --arch x86_64
BINARY="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/x66sync"

mkdir -p dist
APP="dist/X66 Music Sync.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/x66sync"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
clang -fobjc-arc -arch arm64 -arch x86_64 -dynamiclib -framework Foundation -o "$APP/Contents/Resources/now-playing.dylib" Support/NowPlaying/now-playing.m
cp Support/NowPlaying/now-playing.pl "$APP/Contents/Resources/now-playing.pl"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>x66sync</string>
	<key>CFBundleIdentifier</key><string>io.github.d31ruv.x66sync</string>
	<key>CFBundleName</key><string>X66 Music Sync</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSMinimumSystemVersion</key><string>15.0</string>
	<key>LSUIElement</key><true/>
	<key>NSAudioCaptureUsageDescription</key><string>X66 Music Sync listens to what your Mac is playing to light the keyboard in time with the music.</string>
</dict>
</plist>
PLIST
codesign --force --sign - --identifier io.github.d31ruv.x66sync "$APP"
ditto -c -k --keepParent "$APP" "dist/X66-Music-Sync-$VERSION.zip"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "$HOME/Applications/X66 Music Sync.app"
    ditto "$APP" "$HOME/Applications/X66 Music Sync.app"
    echo "Installed $HOME/Applications/X66 Music Sync.app"
fi
echo "Built $APP and dist/X66-Music-Sync-$VERSION.zip"
