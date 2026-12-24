.PHONY: build dmg test live-test icon diagnostics
XCODE = xcodebuild -project Lyricall.xcodeproj -scheme Lyricall -derivedDataPath .build/Xcode
PRODUCTS = .build/Xcode/Build/Products
APP ?= dist/Lyricall.app

build:
	$(XCODE) -configuration Release -destination 'generic/platform=macOS' build
	mkdir -p dist
	ditto "$(PRODUCTS)/Release/Lyricall.app" "$(APP)"
	codesign --verify --deep --strict --all-architectures "$(APP)"

# Package an already built app so the exact binary tested goes into the image.
dmg: .build/installer.tiff
	codesign --verify --deep --strict --all-architectures "$(APP)"
	test "$$(plutil -extract LSMinimumSystemVersion raw -o - "$(APP)/Contents/Info.plist")" = 15.0
	@set -e; for arch in arm64 x86_64; do \
		lipo "$(APP)/Contents/MacOS/Lyricall" -verify_arch "$$arch"; \
		lipo "$(APP)/Contents/Frameworks/MediaRemoteAdapter.framework/MediaRemoteAdapter" -verify_arch "$$arch"; \
	done
	mkdir -p dist
	@set -e; version=$$(plutil -extract CFBundleShortVersionString raw -o - "$(APP)/Contents/Info.plist"); \
	image="dist/Lyricall-$$version-macOS-15-universal.dmg"; \
	python3 -m dmgbuild -s Tools/dmg.py -D app="$(APP)" "Lyricall for macOS 15" "$$image"; \
	hdiutil verify "$$image"; \
	shasum -a 256 "$$image"

.build/installer.tiff: Tools/Installer.swift
	mkdir -p .build
	CLANG_MODULE_CACHE_PATH="$(CURDIR)/.build/module-cache" swift Tools/Installer.swift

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
