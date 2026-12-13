DD = build/DerivedData

.PHONY: gen test run release run-lockscreen icon dmg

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

icon:
	swift scripts/make-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset

dmg:
	scripts/make-dmg.sh

# Spike: lock-screen widget build (private SkyLight). Owner only; agents compile it, never launch it.
run-lockscreen: gen
	xcodebuild -project Gaze.xcodeproj -scheme Gaze -configuration Debug -derivedDataPath build/DerivedData-lockscreen SWIFT_ACTIVE_COMPILATION_CONDITIONS='$$(inherited) DEBUG LOCK_MAC LOCKSCREEN_WIDGET' build
	open "build/DerivedData-lockscreen/Build/Products/Debug/Gaze Dev.app"
