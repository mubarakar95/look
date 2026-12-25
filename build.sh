#!/bin/sh
# ./build.sh          makes out/Look.app for this Mac
# ./build.sh release  also makes out/Look.dmg to give to others
set -eu
cd "$(dirname "$0")"; V=$(cat VERSION); swift build -c release --product Look 2>&1 | grep -E "error:|Build complete" || true
A=out/Look.app; rm -rf "$A" out/Look.iconset; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources" out/Look.iconset; cp "$(swift build -c release --show-bin-path)/Look" "$A/Contents/MacOS/Look"; cp Sources/GazeCore/Resources/words.txt Sources/GazeCore/Resources/eyes.bin Sources/Look/Resources/hyperlegible.woff2 Sources/Look/Resources/FONT-LICENCE.txt LICENSE MODEL_CARD.md "$A/Contents/Resources/"
for s in 16 32 128 256 512; do sips -z $s $s assets/icon.png --out out/Look.iconset/icon_${s}x$s.png >/dev/null; d=$((s * 2)); sips -z $d $d assets/icon.png --out out/Look.iconset/icon_${s}x$s@2x.png >/dev/null; done; iconutil -c icns out/Look.iconset -o "$A/Contents/Resources/Look.icns"; rm -r out/Look.iconset
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.mubarakar.look</string><key>CFBundleName</key><string>Look</string><key>CFBundleExecutable</key><string>Look</string><key>CFBundleIconFile</key><string>Look</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>$V</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>LSApplicationCategoryType</key><string>public.app-category.utilities</string><key>NSHighResolutionCapable</key><true/><key>NSCameraUsageDescription</key><string>Look watches where your eyes point. Pictures are measured and thrown away at once. Nothing is sent.</string></dict></plist>
P
printf '<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>com.apple.security.device.camera</key><true/></dict></plist>' > out/camera.plist
cert() { security find-identity -v -p codesigning 2>/dev/null | awk -v k="$1" 'index($0, k) {print $2; exit}'; }
sign() { codesign --force --options runtime --entitlements out/camera.plist "$@" "$A" 2>/dev/null; }
if [ "${1:-}" = release ]; then ID=$(cert "Developer ID Application"); if [ -n "$ID" ]; then sign --timestamp --sign "$ID"; echo "Signed for everyone"; else sign --sign -; echo "Not signed by a known developer: people must allow it once in System Settings"; fi
else ID=$(cert "Apple Development"); if [ -n "$ID" ] && sign --sign "$ID"; then echo "Signed with your certificate"; else sign --sign -; echo "Signed for this Mac only"; fi; fi
rm out/camera.plist; codesign --verify --strict "$A" && echo "Ready: $PWD/$A"
[ "${1:-}" = release ] || exit 0
D=out/dmg; rm -rf "$D" out/Look.dmg; mkdir "$D"; cp -R "$A" "$D/"; ln -s /Applications "$D/Applications"; hdiutil create -quiet -volname "Look $V" -srcfolder "$D" -format ULFO out/Look.dmg; rm -r "$D"
# Apple's check needs your own sign-in, stored once with: xcrun notarytool store-credentials look
if [ -n "$ID" ] && xcrun notarytool history --keychain-profile look >/dev/null 2>&1; then codesign --sign "$ID" --timestamp out/Look.dmg; xcrun notarytool submit out/Look.dmg --keychain-profile look --wait; xcrun stapler staple out/Look.dmg; fi
(cd out; shasum -a 256 Look.dmg | tee Look.dmg.sha256); ls -lh out/Look.dmg | awk '{print $5}'
