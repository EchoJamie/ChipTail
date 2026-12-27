.PHONY: build build-arm64 build-x86_64 universal run clean install release release-universal sign zip dmg package

APP_NAME = ChipTail
EXECUTABLE = $(APP_NAME)
ARM64_TRIPLE = arm64-apple-macosx14.0
X86_64_TRIPLE = x86_64-apple-macosx14.0
# Separate scratch paths so the two arch builds don't clobber each other.
ARM64_SCRATCH = .build/arm64
X86_64_SCRATCH = .build/x86_64

# SwiftPM's product directory has moved between toolchains, so ask it where the
# binary lands rather than hardcoding .build/<triple>/release.
BUILD_DIR = $(shell swift build -c release --show-bin-path)
ARM64_BUILD_DIR = $(shell swift build -c release --triple $(ARM64_TRIPLE) --scratch-path $(ARM64_SCRATCH) --show-bin-path)
X86_64_BUILD_DIR = $(shell swift build -c release --triple $(X86_64_TRIPLE) --scratch-path $(X86_64_SCRATCH) --show-bin-path)
APP_DIR = .
APP_BUNDLE = $(APP_DIR)/$(APP_NAME).app
export CODESIGN_IDENTITY ?= Apple Development
SIGN_APP = case "$$CODESIGN_IDENTITY" in \
	"Apple Development"|"Apple Development: "*) codesign --force --timestamp=none --sign "$$CODESIGN_IDENTITY" "$(APP_BUNDLE)" ;; \
	*) echo "请使用 Apple Development 签名身份" >&2; exit 1 ;; esac

build:
	swift build -c release

build-arm64:
	swift build -c release --triple $(ARM64_TRIPLE) --scratch-path $(ARM64_SCRATCH)

build-x86_64:
	swift build -c release --triple $(X86_64_TRIPLE) --scratch-path $(X86_64_SCRATCH)

$(APP_NAME).app: release
universal: release-universal
release: build
release-universal: build-arm64 build-x86_64

release release-universal: Info.plist AppIcon.icns LICENSE
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS" "$(APP_BUNDLE)/Contents/Resources"
	@if [ "$@" = release-universal ]; then \
		lipo -create "$(ARM64_BUILD_DIR)/$(EXECUTABLE)" "$(X86_64_BUILD_DIR)/$(EXECUTABLE)" -output "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE)"; \
	else \
		cp "$(BUILD_DIR)/$(EXECUTABLE)" "$(APP_BUNDLE)/Contents/MacOS/"; \
	fi
	@cp Info.plist "$(APP_BUNDLE)/Contents/"
	@cp AppIcon.icns LICENSE "$(APP_BUNDLE)/Contents/Resources/"
	@$(SIGN_APP)

sign:
	@if [ -d "$(APP_BUNDLE)" ]; then \
		$(SIGN_APP); \
	else \
		$(MAKE) release; \
	fi

zip dmg package:
	@/bin/bash scripts/build-dmg.sh $@

run: release
	@open "$(APP_BUNDLE)"

install: release
	@cp -R "$(APP_BUNDLE)" "/Applications/"
	@echo "Installed to /Applications/$(APP_NAME).app"

clean:
	rm -rf "$(APP_NAME).app" dist .build
