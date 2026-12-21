.PHONY: build test live-test icon diagnostics
XCODE = xcodebuild -project Lyricall.xcodeproj -scheme Lyricall -derivedDataPath .build/Xcode
PRODUCTS = .build/Xcode/Build/Products

build:
	$(XCODE) -configuration Release -destination 'generic/platform=macOS' build
	mkdir -p dist
	ditto "$(PRODUCTS)/Release/Lyricall.app" dist/Lyricall.app
	codesign --verify --deep --strict dist/Lyricall.app

test:
	swift test --package-path LyricCore --scratch-path .build/tests

live-test:
	LYRICALL_LIVE_TEST=1 $(MAKE) test

icon:
	mkdir -p .build/Lyricall.iconset
	CLANG_MODULE_CACHE_PATH="$(CURDIR)/.build/module-cache" swift Tools/Icon.swift
	iconutil -c icns .build/Lyricall.iconset -o Resources/Lyricall.icns

diagnostics:
	$(XCODE) -configuration Debug -destination 'platform=macOS,arch=$(shell uname -m)' build
	mkdir -p .build/renders
	LYRICALL_DIAGNOSTICS="$(CURDIR)/.build/renders" "$(PRODUCTS)/Debug/Lyricall.app/Contents/MacOS/Lyricall"
