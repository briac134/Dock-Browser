APP_NAME     := DockBrowser
BUNDLE_ID    := com.example.dockbrowser
VERSION      := 1.0.0
BUILD_DIR    := build
APP_BUNDLE   := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS     := $(APP_BUNDLE)/Contents
MACOS_DIR    := $(CONTENTS)/MacOS
RES_DIR      := $(CONTENTS)/Resources
DMG_NAME     := $(APP_NAME)-$(VERSION).dmg
DMG_PATH     := $(BUILD_DIR)/$(DMG_NAME)
INSTALL_DIR  := /Applications

SWIFT        := swiftc
SOURCES      := $(wildcard Sources/*.swift)
FRAMEWORKS   := -framework Cocoa -framework WebKit
SWIFTFLAGS   := -O -parse-as-library

.PHONY: all build run install dmg clean sign

all: build

build: $(APP_BUNDLE)

$(APP_BUNDLE): $(SOURCES) Info.plist $(wildcard Resources/*)
	@set -e; \
	trap 'status=$$?; if [ $$status -ne 0 ]; then rm -rf "$(APP_BUNDLE)"; fi' 0; \
	echo "==> Compilation (Apple Silicon arm64)"; \
	mkdir -p $(MACOS_DIR) $(RES_DIR); \
	$(SWIFT) $(SWIFTFLAGS) -target arm64-apple-macos12.0 \
	    $(FRAMEWORKS) $(SOURCES) -o $(MACOS_DIR)/$(APP_NAME); \
	cp Info.plist $(CONTENTS)/Info.plist; \
	if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns $(RES_DIR)/; fi; \
	echo -n "APPL????" > $(CONTENTS)/PkgInfo; \
	$(MAKE) --no-print-directory sign; \
	echo "==> Build OK : $(APP_BUNDLE)"

# Signature personnelle (ad-hoc, pas de compte développeur)
sign:
	@codesign --force --deep --sign - $(APP_BUNDLE)

# Lance l'app sans l'installer (rebuild si besoin)
run: build
	@echo "==> Lancement de $(APP_NAME)"
	@open $(APP_BUNDLE)

# Build + copie dans /Applications
install: build
	@echo "==> Installation dans $(INSTALL_DIR)"
	@rm -rf $(INSTALL_DIR)/$(APP_NAME).app
	@cp -R $(APP_BUNDLE) $(INSTALL_DIR)/
	@echo "==> Installé : $(INSTALL_DIR)/$(APP_NAME).app"

# Fabrique un DMG partageable
dmg: build
	@echo "==> Création du DMG"
	@rm -f $(DMG_PATH)
	@chmod +x scripts/make-dmg.sh
	@scripts/make-dmg.sh "$(APP_BUNDLE)" "$(DMG_PATH)" "$(APP_NAME)"
	@echo "==> DMG : $(DMG_PATH)"

clean:
	@rm -rf $(BUILD_DIR)
