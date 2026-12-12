DD = build/DerivedData

.PHONY: gen test run release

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
