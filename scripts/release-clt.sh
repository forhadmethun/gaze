#!/bin/bash
# Builds Release without Xcode (Command Line Tools only), installs /Applications/Gaze.app and opens it.
# Limits: no App Intents metadata (Siri and Shortcuts actions) and no asset catalog, because those need Xcode.
# Keep the bundle settings below in step with the Release config in project.yml.
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="$PWD"
WORK="$ROOT/build/clt"
APP="$WORK/Gaze.app"
DEST="/Applications/Gaze.app"
MIN_MACOS="15.0"

export DEVELOPER_DIR=/Library/Developer/CommandLineTools
# The macOS 27 SDK makes SwiftUI's @State a macro whose compiler plugin ships only with Xcode, so use a 26 SDK.
SDKROOT="$(find "$DEVELOPER_DIR/SDKs" -maxdepth 1 -name 'MacOSX26*.sdk' 2>/dev/null | sort -V | tail -1)"
if [ -z "$SDKROOT" ]; then
    echo "No macOS 26 SDK in $DEVELOPER_DIR/SDKs." >&2
    echo "Install Command Line Tools for Xcode 26, or install Xcode and use: make release" >&2
    exit 1
fi
export SDKROOT

# A throwaway package that compiles App/Sources against GazeKit.
mkdir -p "$WORK/Sources"
ln -sfn "$ROOT/App/Sources" "$WORK/Sources/Gaze"
cat > "$WORK/Package.swift" <<PKG
// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "GazeApp",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "../../Packages/GazeKit")],
    targets: [
        .executableTarget(
            name: "Gaze",
            dependencies: [
                .product(name: "GazeCore", package: "GazeKit"),
                .product(name: "GazeSignals", package: "GazeKit"),
                .product(name: "GazeUI", package: "GazeKit"),
            ],
            swiftSettings: [.define("LOCK_MAC")]
        ),
    ]
)
PKG
swift build --package-path "$WORK" -c release
BIN="$(swift build --package-path "$WORK" -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Gaze" "$APP/Contents/MacOS/Gaze"
ditto "$BIN/GazeKit_GazeCore.bundle" "$APP/Contents/Resources/GazeKit_GazeCore.bundle"
cp App/Resources/gaze-cli.sh "$APP/Contents/Resources/"

ICONSET="$WORK/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir "$ICONSET"
cp App/Resources/Assets.xcassets/AppIcon.appiconset/*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

PLIST="$APP/Contents/Info.plist"
sed -e 's/\$(EXECUTABLE_NAME)/Gaze/g' \
    -e 's/\$(PRODUCT_NAME)/Gaze/g' \
    -e 's/\$(PRODUCT_BUNDLE_IDENTIFIER)/dev.gaze.Gaze/g' \
    -e 's/\$(GAZE_URL_SCHEME)/gaze/g' \
    -e "s/\\\$(MACOSX_DEPLOYMENT_TARGET)/$MIN_MACOS/g" App/Info.plist > "$PLIST"
if grep -n '\$(' "$PLIST"; then
    echo "App/Info.plist uses a build setting this script does not fill in (listed above)." >&2
    exit 1
fi
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$PLIST"
plutil -lint "$PLIST"

# Same identity as make release when Config/Signing.xcconfig exists, otherwise ad-hoc.
IDENTITY=""
if [ -f Config/Signing.xcconfig ]; then
    IDENTITY="$(sed -n 's/^CODE_SIGN_IDENTITY *= *//p' Config/Signing.xcconfig)"
fi
codesign --force --options runtime --entitlements App/Gaze.entitlements --sign "${IDENTITY:--}" "$APP"
codesign --verify --deep --strict "$APP"

# Everything built and verified: only now touch the installed app.
if pgrep -xq Gaze; then
    osascript -e 'quit app "Gaze"'
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -xq Gaze || break
        sleep 0.5
    done
    if pgrep -xq Gaze; then
        echo "Gaze is still running. Quit it from its menu, then re-run this script." >&2
        exit 1
    fi
fi
rm -rf "$DEST"
ditto "$APP" "$DEST"
open "$DEST"
echo "Installed and opened $DEST"
