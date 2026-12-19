TMPDIR ?= /tmp
BUILD := $(TMPDIR)/per-window-ime-build
SWIFT_ARGS := --scratch-path "$(BUILD)" --cache-path "$(BUILD)/cache" --manifest-cache local
export CLANG_MODULE_CACHE_PATH := $(BUILD)/modules
APP := $(BUILD)/Per Window IME.app
CONTENTS := $(APP)/Contents
SIGN_IDENTITY ?= -
NOTARY_PROFILE ?= notarytool-profile
VERSION = $(shell plutil -extract CFBundleShortVersionString raw "$(CONTENTS)/Info.plist")
ARCHIVE = $(BUILD)/PerWindowIME-$(VERSION).zip

.PHONY: check lint test build app notarize
check: lint test app

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Scripts Package.swift
	plutil -lint Resources/Info.plist Resources/*.lproj/Localizable.strings

test:
	swift test $(SWIFT_ARGS) -Xswiftc -warnings-as-errors

build:
	swift build $(SWIFT_ARGS) -c release -Xswiftc -warnings-as-errors

app: build
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources" "$(BUILD)/PerWindowIME.iconset"
	install -m 755 "$(BUILD)/release/PerWindowIME" "$(CONTENTS)/MacOS/PerWindowIME"
	cp Resources/Info.plist "$(CONTENTS)/Info.plist"
	cp -R Resources/*.lproj "$(CONTENTS)/Resources/"
	swift Scripts/Icon.swift "$(BUILD)/PerWindowIME.iconset"
	iconutil -c icns "$(BUILD)/PerWindowIME.iconset" -o "$(CONTENTS)/Resources/PerWindowIME.icns"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP)"
	codesign --verify --strict --verbose=2 "$(APP)"
	@echo "$(APP)"

# Use the pre-signed distribution bundle without rebuilding or replacing its signature.
notarize:
	test "$$(plutil -extract CFBundleIdentifier raw "$(CONTENTS)/Info.plist")" = dev.miorin.PerWindowIME
	codesign --verify --strict --all-architectures \
		-R="anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$(APP)"
	mkdir -p "$(BUILD)"
	@if ! xcrun stapler validate "$(APP)" >/dev/null 2>&1; then \
		ditto -c -k --keepParent "$(APP)" "$(BUILD)/submission.zip" && \
		xcrun notarytool submit "$(BUILD)/submission.zip" --keychain-profile "$(NOTARY_PROFILE)" --wait && \
		xcrun stapler staple "$(APP)" && xcrun stapler validate "$(APP)"; \
	fi
	spctl --assess --type execute --verbose "$(APP)"
	ditto -c -k --keepParent "$(APP)" "$(ARCHIVE)"
	shasum -a 256 "$(ARCHIVE)"
