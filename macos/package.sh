#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Keep the distribution native to Apple Silicon even on an Intel CI host.
version="${CLICKLIVE_VERSION:-0.4.6}"
arch="${CLICKLIVE_ARCH:-$(uname -m)}"
swift build -c release --arch "$arch"
bin=$(swift build -c release --arch "$arch" --show-bin-path)
lipo "$bin/ClickLive" -verify_arch "$arch"
mkdir -p ../dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/ClickLive.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/web"
cp ../shared/brand/ClickLive.icns "$app/Contents/Resources/"
cp ../shared/brand/logo.png "$app/Contents/Resources/"
cp "$bin/ClickLive" "$app/Contents/MacOS/"
cp -R ../web/dist/. "$app/Contents/Resources/web/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>ClickLive</string>
<key>CFBundleExecutable</key><string>ClickLive</string>
<key>CFBundleIconFile</key><string>ClickLive.icns</string>
<key>CFBundleIdentifier</key><string>app.clicklive.desktop</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$((${GITHUB_RUN_NUMBER:-1} + 6))</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSLocalNetworkUsageDescription</key><string>Permitir el control del metrónomo desde la red local.</string>
</dict></plist>
PLIST
xattr -cr "$app"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
hdiutil create -ov -volname ClickLive -srcfolder "$stage" -format UDZO ../dist/ClickLive-$version.dmg
