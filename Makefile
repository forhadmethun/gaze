DD = build/DerivedData

.PHONY: gen test run release release-clt run-lockscreen icon dmg screenshots

gen:
	xcodegen generate

test:
	cd Packages/GazeKit && swift test

run: gen
	xcodebuild -project Gaze.xcodeproj -scheme Gaze -configuration Debug -derivedDataPath $(DD) build
	open "$(DD)/Build/Products/Debug/Gaze Dev.app"

release: gen
	xcodebuild -project Gaze.xcodeproj -scheme Gaze -configuration Release -derivedDataPath $(DD) build
	rm -rf /Applications/Gaze.app
	cp -R "$(DD)/Build/Products/Release/Gaze.app" /Applications/Gaze.app

# Release build and install without Xcode, using only the Command Line Tools.
release-clt:
	scripts/release-clt.sh

icon:
	swift scripts/make-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset

dmg:
	scripts/make-dmg.sh

# Renders docs/images/*.png offscreen with ImageRenderer (no screen capture, no app launch).
screenshots:
	mkdir -p docs/images
	cd Packages/GazeKit && GAZE_SCREENSHOTS="$(CURDIR)/docs/images" swift test --filter ScreenshotTests
	sips -Z 1600 docs/images/break-*.png >/dev/null
	cp App/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png docs/images/icon.png

# Spike: lock-screen widget build (private SkyLight). Owner only; agents compile it, never launch it.
run-lockscreen: gen
	xcodebuild -project Gaze.xcodeproj -scheme Gaze -configuration Debug -derivedDataPath build/DerivedData-lockscreen SWIFT_ACTIVE_COMPILATION_CONDITIONS='$$(inherited) DEBUG LOCK_MAC LOCKSCREEN_WIDGET' build
	open "build/DerivedData-lockscreen/Build/Products/Debug/Gaze Dev.app"
