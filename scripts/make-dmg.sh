#!/bin/bash
# Builds Release and packs build/Gaze-<version>.dmg. Never installs anything and never writes outside build/.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate
xcodebuild -project Gaze.xcodeproj -scheme Gaze -configuration Release -derivedDataPath build/DerivedData build

app="build/DerivedData/Build/Products/Release/Gaze.app"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
staging="build/dmg-staging"
dmg="build/Gaze-$version.dmg"

rm -rf "$staging" "$dmg"
mkdir -p "$staging"
cp -R "$app" "$staging/Gaze.app"
ln -s /Applications "$staging/Applications"
hdiutil create -volname Gaze -srcfolder "$staging" -ov -format UDZO "$dmg"
rm -rf "$staging"
echo "Wrote $dmg"
