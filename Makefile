.PHONY: build build-arm64 build-x86_64 universal run clean install release release-universal sign zip dmg package

APP_NAME = M Monitor
EXECUTABLE = MMonitor
ARM64_TRIPLE = arm64-apple-macosx14.0
X86_64_TRIPLE = x86_64-apple-macosx14.0
# Separate scratch paths so the two arch builds don't clobber each other.
ARM64_SCRATCH = .build/arm64
X86_64_SCRATCH = .build/x86_64

# SwiftPM's product directory has moved between toolchains, so ask it where the
# binary lands rather than hardcoding .build/<triple>/release.
BUILD_DIR := $(shell swift build -c release --show-bin-path)
ARM64_BUILD_DIR := $(shell swift build -c release --triple $(ARM64_TRIPLE) --scratch-path $(ARM64_SCRATCH) --show-bin-path)
X86_64_BUILD_DIR := $(shell swift build -c release --triple $(X86_64_TRIPLE) --scratch-path $(X86_64_SCRATCH) --show-bin-path)
APP_BUNDLE = $(APP_NAME).app
DIST_DIR = dist
VERSION := $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
ZIP_NAME = MMonitor-$(VERSION)-macOS-universal.zip
DMG_NAME = MMonitor-$(VERSION)-macOS-universal.dmg
CODESIGN_IDENTITY ?= -

build:
	swift build -c release

build-arm64:
	swift build -c release --triple $(ARM64_TRIPLE) --scratch-path $(ARM64_SCRATCH)

build-x86_64:
	swift build -c release --triple $(X86_64_TRIPLE) --scratch-path $(X86_64_SCRATCH)

$(APP_BUNDLE): build Info.plist
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	@mkdir -p "$(APP_BUNDLE)/Contents/Resources"
	@cp "$(BUILD_DIR)/$(EXECUTABLE)" "$(APP_BUNDLE)/Contents/MacOS/"
	@cp Info.plist "$(APP_BUNDLE)/Contents/"
	@cp AppIcon.icns "$(APP_BUNDLE)/Contents/Resources/" 2>/dev/null || true
	@echo "Built $(APP_BUNDLE)"

universal: build-arm64 build-x86_64 Info.plist
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	@mkdir -p "$(APP_BUNDLE)/Contents/Resources"
	@lipo -create "$(ARM64_BUILD_DIR)/$(EXECUTABLE)" "$(X86_64_BUILD_DIR)/$(EXECUTABLE)" -output "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE)"
	@cp Info.plist "$(APP_BUNDLE)/Contents/"
	@cp AppIcon.icns "$(APP_BUNDLE)/Contents/Resources/" 2>/dev/null || true
	@echo "Built universal $(APP_BUNDLE)"

release: $(APP_BUNDLE)

release-universal: universal

sign:
	@test -d "$(APP_BUNDLE)" || $(MAKE) release
	@codesign --force --deep --sign "$(CODESIGN_IDENTITY)" "$(APP_BUNDLE)"
	@codesign --verify --deep --strict --verbose=2 "$(APP_BUNDLE)"
	@echo "Signed $(APP_BUNDLE) with $(CODESIGN_IDENTITY)"

zip: universal
	@$(MAKE) sign
	@mkdir -p "$(DIST_DIR)"
	@rm -f "$(DIST_DIR)/$(ZIP_NAME)"
	@ditto -c -k --sequesterRsrc --keepParent "$(APP_BUNDLE)" "$(DIST_DIR)/$(ZIP_NAME)"
	@echo "Created $(DIST_DIR)/$(ZIP_NAME)"

dmg: universal
	@$(MAKE) sign
	@mkdir -p "$(DIST_DIR)"
	@rm -rf "$(DIST_DIR)/dmg-root"
	@mkdir -p "$(DIST_DIR)/dmg-root"
	@cp -R "$(APP_BUNDLE)" "$(DIST_DIR)/dmg-root/"
	@ln -s /Applications "$(DIST_DIR)/dmg-root/Applications"
	@hdiutil create -volname "$(APP_NAME)" -srcfolder "$(DIST_DIR)/dmg-root" -ov -format UDZO "$(DIST_DIR)/$(DMG_NAME)"
	@rm -rf "$(DIST_DIR)/dmg-root"
	@echo "Created $(DIST_DIR)/$(DMG_NAME)"

package: universal
	@$(MAKE) sign
	@mkdir -p "$(DIST_DIR)"
	@rm -f "$(DIST_DIR)/$(ZIP_NAME)" "$(DIST_DIR)/$(DMG_NAME)"
	@ditto -c -k --sequesterRsrc --keepParent "$(APP_BUNDLE)" "$(DIST_DIR)/$(ZIP_NAME)"
	@rm -rf "$(DIST_DIR)/dmg-root"
	@mkdir -p "$(DIST_DIR)/dmg-root"
	@cp -R "$(APP_BUNDLE)" "$(DIST_DIR)/dmg-root/"
	@ln -s /Applications "$(DIST_DIR)/dmg-root/Applications"
	@hdiutil create -volname "$(APP_NAME)" -srcfolder "$(DIST_DIR)/dmg-root" -ov -format UDZO "$(DIST_DIR)/$(DMG_NAME)"
	@rm -rf "$(DIST_DIR)/dmg-root"
	@echo "Created $(DIST_DIR)/$(ZIP_NAME)"
	@echo "Created $(DIST_DIR)/$(DMG_NAME)"

run: $(APP_BUNDLE)
	@open "$(APP_BUNDLE)"

install: $(APP_BUNDLE)
	@cp -R "$(APP_BUNDLE)" "/Applications/"
	@echo "Installed to /Applications/$(APP_BUNDLE)"

clean:
	rm -rf "$(APP_BUNDLE)" "$(DIST_DIR)" .build
