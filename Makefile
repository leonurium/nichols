# Ultimate Bar (codename: nichols)
#
# Brand and identity live here, once. Everything else is derived.
BRAND_NAME      ?= Ultimate Bar
CODENAME        ?= nichols
BUNDLE_ID       ?= com.leonurium.nichols
MARKETING_VER   ?= 0.0.1
BUILD_NUMBER    ?= 1
EXECUTABLE      := UltimateBar
APP_BUNDLE      := build/$(BRAND_NAME).app

# Signing: identity is auto-detected when exactly one Developer ID exists, so
# `make release` works without repeating a long string. Override to be explicit.
#   make release SIGN_IDENTITY="Developer ID Application: Name (TEAMID)"
SIGN_IDENTITY   ?= $(shell security find-identity -v -p codesigning 2>/dev/null \
                     | sed -n 's/.*"\(Developer ID Application: [^"]*\)"/\1/p' \
                     | head -1)
TEAM_ID         ?= VC83XAQ3UM
NOTARY_PROFILE  ?= nichols-notary

# Set to 1 to compile in the persistent Control Strip strategy (Direct builds).
PRIVATE_TOUCHBAR ?= 1

SWIFT_FLAGS := -c release
ifeq ($(PRIVATE_TOUCHBAR),1)
SWIFT_FLAGS += -Xswiftc -DNICHOLS_PRIVATE_TOUCHBAR
endif

.PHONY: all bootstrap l10n build bundle mas-bundle run test clean \
        preflight check-identity sign-adhoc sign notarize dmg release verify universal

all: build bundle

bootstrap:
	@mkdir -p build
	@sed -e 's|@BUNDLE_ID@|$(BUNDLE_ID)|g' \
	     -e 's|@BRAND_NAME@|$(BRAND_NAME)|g' \
	     -e 's|@VERSION@|$(MARKETING_VER)|g' \
	     -e 's|@BUILD_NUMBER@|$(BUILD_NUMBER)|g' \
	     Packaging/Info.plist.template > build/Info.plist
	@echo "Generated build/Info.plist for $(BRAND_NAME) $(MARKETING_VER) ($(BUNDLE_ID))"

# TCA's macro plugins are not resolved by SwiftPM's multi-arch build, so each
# architecture is built separately and combined with lipo. See ADR-015.
build:
	swift build $(SWIFT_FLAGS) --arch arm64
	swift build $(SWIFT_FLAGS) --arch x86_64
	@mkdir -p build
	lipo -create \
		.build/arm64-apple-macosx/release/$(EXECUTABLE) \
		.build/x86_64-apple-macosx/release/$(EXECUTABLE) \
		-output build/$(EXECUTABLE)-universal
	@lipo -info build/$(EXECUTABLE)-universal

# Locate the combined universal binary.
universal:
	@if [ -f "build/$(EXECUTABLE)-universal" ]; then \
		echo "build/$(EXECUTABLE)-universal"; \
	else \
		echo "ERROR: could not find built executable" >&2; exit 1; \
	fi

verify: bootstrap
	@BIN=$$($(MAKE) -s universal); \
	echo "Binary: $$BIN"; \
	lipo -info "$$BIN"; \
	echo "--- FoundationModels (must be weak so Intel/macOS 13 run):"; \
	otool -L "$$BIN" | grep -i FoundationModels || true; \
	echo "--- Private DFR linkage (must be none; resolved via dlsym):"; \
	if otool -L "$$BIN" | grep -qi DFRFoundation; then \
		echo "FAIL: DFRFoundation is linked directly"; exit 1; \
	else \
		echo "OK: no DFRFoundation load command"; \
	fi; \
	echo "--- Private symbol imports (must be none):"; \
	if nm -u "$$BIN" | grep -qE "DFRGetStatus|DFRSetStatus|DFRElement"; then \
		echo "FAIL: private symbols are imported"; exit 1; \
	else \
		echo "OK: no private symbols imported"; \
	fi

# Compiles the String Catalog into per-language .lproj folders. SwiftPM copies
# an .xcstrings verbatim and macOS cannot read that at runtime, so the Makefile
# does the compilation. See ADR-020.
l10n:
	@rm -rf build/l10n
	@mkdir -p build/l10n
	xcrun xcstringstool compile Packaging/Localizable.xcstrings \
		--output-directory build/l10n
	@for d in build/l10n/*.lproj; do \
		plutil -lint "$$d/Localizable.strings" > /dev/null || exit 1; \
	done
	@echo "Compiled: $$(ls build/l10n | tr '\n' ' ')"

bundle: bootstrap build l10n
	@BIN=$$($(MAKE) -s universal); \
	rm -rf "$(APP_BUNDLE)"; \
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS" "$(APP_BUNDLE)/Contents/Resources"; \
	cp "$$BIN" "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE)"; \
	cp build/Info.plist "$(APP_BUNDLE)/Contents/Info.plist"; \
	if [ -d "build/AppIcon.icns" ] || [ -f "Packaging/AppIcon.icns" ]; then \
		cp Packaging/AppIcon.icns "$(APP_BUNDLE)/Contents/Resources/AppIcon.icns"; \
	fi; \
	for lproj in build/l10n/*.lproj; do \
		cp -R "$$lproj" "$(APP_BUNDLE)/Contents/Resources/"; \
	done; \
	printf 'APPL????' > "$(APP_BUNDLE)/Contents/PkgInfo"; \
	echo "Bundled $(APP_BUNDLE)"; \
	echo "Localizations: $$(ls "$(APP_BUNDLE)/Contents/Resources" | grep lproj | tr '\n' ' ')"

# App Store variant: private strategies compiled out, sandboxed.
mas-bundle: build
	@BIN=$$($(MAKE) -s universal); \
	rm -rf "build/$(BRAND_NAME)-mas.app"; \
	mkdir -p "build/$(BRAND_NAME)-mas.app/Contents/MacOS" "build/$(BRAND_NAME)-mas.app/Contents/Resources"; \
	cp "$$BIN" "build/$(BRAND_NAME)-mas.app/Contents/MacOS/$(EXECUTABLE)"; \
	cp build/Info.plist "build/$(BRAND_NAME)-mas.app/Contents/Info.plist"; \
	echo "Bundled MAS variant (public APIs only)"

run: bundle
	open "$(APP_BUNDLE)"

test:
	swift test

# --- Release pipeline ---------------------------------------------------------
#
# Hardened runtime + Developer ID. There is nothing nested in this bundle, so
# --deep is deliberately NOT used: it is deprecated and can sign nested code
# with the wrong identity.
#
#   make release SIGN_IDENTITY="Developer ID Application: Name (TEAMID)"
#
# Requires a notary keychain profile first:
#   xcrun notarytool store-credentials nichols-notary --apple-id ... --team-id ... --password ...

# Verifies every prerequisite for a distributable release. Run this BEFORE
# waiting on a long build to discover a missing certificate.
preflight:
	@ok=1; \
	echo "=== Release preflight ==="; \
	if [ -z "$(SIGN_IDENTITY)" ]; then \
		echo "FAIL  SIGN_IDENTITY not set"; ok=0; \
	elif security find-identity -v -p codesigning | grep -qF "$(SIGN_IDENTITY)"; then \
		echo "ok    identity: $(SIGN_IDENTITY)"; \
	else \
		echo "FAIL  identity not in keychain: $(SIGN_IDENTITY)"; ok=0; \
	fi; \
	if xcrun notarytool history --keychain-profile "$(NOTARY_PROFILE)" >/dev/null 2>&1; then \
		echo "ok    notary profile: $(NOTARY_PROFILE)"; \
	else \
		echo "FAIL  no notary profile named $(NOTARY_PROFILE)"; \
		echo "      xcrun notarytool store-credentials $(NOTARY_PROFILE) \\"; \
		echo "        --apple-id <you@example.com> --team-id $(or $(TEAM_ID),<TEAMID>) --password <app-specific-password>"; \
		ok=0; \
	fi; \
	echo "=== identities on this machine ==="; \
	security find-identity -v -p codesigning | sed 's/^/      /'; \
	if [ $$ok -eq 0 ]; then echo "=== NOT READY ==="; exit 1; fi; \
	echo "=== READY ==="

check-identity:
	@if [ -z "$(SIGN_IDENTITY)" ]; then \
		echo "ERROR: SIGN_IDENTITY is not set." >&2; \
		echo "Available identities:" >&2; \
		security find-identity -v -p codesigning | sed 's/^/  /' >&2; \
		exit 1; \
	fi
	@if ! security find-identity -v -p codesigning | grep -qF "$(SIGN_IDENTITY)"; then \
		echo "ERROR: identity not found in keychain: $(SIGN_IDENTITY)" >&2; \
		security find-identity -v -p codesigning | sed 's/^/  /' >&2; \
		exit 1; \
	fi

sign: check-identity bundle
	codesign --force --options runtime --timestamp \
		--sign "$(SIGN_IDENTITY)" "$(APP_BUNDLE)"
	codesign --verify --strict --verbose=2 "$(APP_BUNDLE)"
	@echo "--- Signature:"
	@codesign -dvvv "$(APP_BUNDLE)" 2>&1 | grep -E "Authority|TeamIdentifier|Identifier|flags" || true

# Notarizes the .app and staples the ticket so it validates offline.
notarize: sign
	ditto -c -k --keepParent "$(APP_BUNDLE)" build/notarize.zip
	xcrun notarytool submit build/notarize.zip \
		--keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(APP_BUNDLE)"
	xcrun stapler validate "$(APP_BUNDLE)"
	spctl --assess --type execute --verbose=2 "$(APP_BUNDLE)"
	rm -f build/notarize.zip

# The DMG is what users download, so it needs its own signature and its own
# notarization. Built from the already-stapled app.
dmg: notarize
	@rm -rf build/dmg "build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	@mkdir -p build/dmg
	@cp -R "$(APP_BUNDLE)" build/dmg/
	@ln -sf /Applications build/dmg/Applications
	hdiutil create -volname "$(BRAND_NAME)" -srcfolder build/dmg \
		-ov -format UDZO "build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	@rm -rf build/dmg
	codesign --force --timestamp --sign "$(SIGN_IDENTITY)" "build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	xcrun notarytool submit "build/$(BRAND_NAME)-$(MARKETING_VER).dmg" \
		--keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	xcrun stapler validate "build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	spctl --assess --type open --context context:primary-signature --verbose=2 \
		"build/$(BRAND_NAME)-$(MARKETING_VER).dmg"
	@echo "Released build/$(BRAND_NAME)-$(MARKETING_VER).dmg"

release: dmg

# Ad-hoc signature for local testing only. Does NOT satisfy Gatekeeper on other
# Macs, but proves the bundle structure is signable.
sign-adhoc: bundle
	codesign --force --sign - "$(APP_BUNDLE)"
	codesign --verify --strict --verbose=2 "$(APP_BUNDLE)"
	@echo "Ad-hoc signed. For local runs only; not distributable."

clean:
	swift package clean
	rm -rf build .build
