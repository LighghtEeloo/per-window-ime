TMPDIR ?= /tmp
BUILD := $(TMPDIR)/window-input-build
SWIFT_ARGS := --scratch-path "$(BUILD)" --cache-path "$(BUILD)/cache" --manifest-cache local
export CLANG_MODULE_CACHE_PATH := $(BUILD)/modules

.PHONY: check lint test build
check: lint test build

lint:
	xcrun swift-format lint --strict --recursive Sources Tests Package.swift

test:
	swift test $(SWIFT_ARGS) -Xswiftc -warnings-as-errors

build:
	swift build $(SWIFT_ARGS) -c release -Xswiftc -warnings-as-errors
