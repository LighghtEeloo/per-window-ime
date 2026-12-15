TMPDIR ?= /tmp
BUILD := $(TMPDIR)/window-input-build
SWIFT_ARGS := --scratch-path "$(BUILD)" --cache-path "$(BUILD)/cache" --manifest-cache local
export CLANG_MODULE_CACHE_PATH := $(BUILD)/modules
APP := $(BUILD)/Window Input.app
CONTENTS := $(APP)/Contents
SIGN_IDENTITY ?= -

.PHONY: check lint test build app
check: lint test app

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Scripts Package.swift
	plutil -lint Resources/Info.plist Resources/*.lproj/Localizable.strings

test:
	swift test $(SWIFT_ARGS) -Xswiftc -warnings-as-errors

build:
	swift build $(SWIFT_ARGS) -c release -Xswiftc -warnings-as-errors

app: build
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources" "$(BUILD)/WindowInput.iconset"
	install -m 755 "$(BUILD)/release/WindowInput" "$(CONTENTS)/MacOS/WindowInput"
	cp Resources/Info.plist "$(CONTENTS)/Info.plist"
	cp -R Resources/*.lproj "$(CONTENTS)/Resources/"
	swift Scripts/Icon.swift "$(BUILD)/WindowInput.iconset"
	iconutil -c icns "$(BUILD)/WindowInput.iconset" -o "$(CONTENTS)/Resources/WindowInput.icns"
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP)"
	codesign --verify --strict --verbose=2 "$(APP)"
	@echo "$(APP)"
