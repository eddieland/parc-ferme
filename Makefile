SIMULATOR ?= iPhone 17
SWIFT_FILES = App AppTests Widgets Watch WatchWidgets Packages
XCODEBUILD = xcodebuild -project ParcFerme.xcodeproj -scheme ParcFerme
# Made by `make build`, and read by `make test-kit`.
BUILT_APP = build/device/Build/Products/Release-iphoneos/ParcFerme.app

# Comes with Xcode 27.3, which CI uses. Another version may lay out the code differently.
SWIFT_FORMAT_VERSION := 6.4.4
XCODEGEN := .tools/xcodegen/xcodegen/bin/xcodegen
SWIFTLINT := .tools/swiftlint/swiftlint
# These run through uvx, which fetches them on first use. Only make and uv (https://docs.astral.sh/uv/) are needed.
RUMDL := uvx rumdl==0.4.4
EC := uvx --from editorconfig-checker==3.11.1 ec
ACTIONLINT := uvx --from actionlint-py==1.7.12.25 actionlint
ZIZMOR := uvx zizmor==1.33.1

# One target for each tool, so that `make lint` shows every tool's findings and not only the first one's.
LINTS := lint-layout lint-swift lint-identity lint-markdown lint-editorconfig lint-workflows \
	lint-workflow-security

.PHONY: tools project build test test-kit lint format $(LINTS)

tools: ## Install the pinned XcodeGen and SwiftLint into .tools/; the targets below do it when needed
	scripts/install-tools.sh

.tools/installed: scripts/install-tools.sh
	scripts/install-tools.sh

project: .tools/installed ## Write ParcFerme.xcodeproj from project.yml
	$(XCODEGEN) generate --quiet

build: project ## Release build for a device, unsigned, with the watch app inside
	$(XCODEBUILD) build -derivedDataPath build/device -configuration Release \
		-destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet
	@test -d $(BUILT_APP) || { echo "error: no app at $(BUILT_APP)" >&2; exit 1; }

test: project ## Every test that a simulator can run, in the one named by SIMULATOR
	$(XCODEBUILD) test -derivedDataPath build/simulator -destination 'platform=iOS Simulator,name=$(SIMULATOR)'

test-kit: ## The shared package's tests, and those of the last built app, on the Mac: no simulator
	BUILT_APP='$(CURDIR)/$(BUILT_APP)' swift test --package-path Packages/ParcFermeKit

lint: ## Every check but the compiler's; changes nothing
	@$(MAKE) --no-print-directory --keep-going $(LINTS)

lint-layout:
	@test "$$(swift format --version)" = $(SWIFT_FORMAT_VERSION) || \
		echo "note: CI uses swift-format $(SWIFT_FORMAT_VERSION), this is $$(swift format --version)"
	swift format lint --strict --parallel --recursive $(SWIFT_FILES)

lint-swift: .tools/installed
	$(SWIFTLINT) lint --strict --quiet

lint-identity:
	scripts/check-identity.sh

lint-markdown:
	$(RUMDL) check --quiet .

lint-editorconfig:
	$(EC)

lint-workflows:
	$(ACTIONLINT)

# Offline, so that it needs no GitHub token and gives the same answer on every machine.
lint-workflow-security:
	$(ZIZMOR) --offline --quiet .

format: .tools/installed ## Fix in place what can be fixed
	$(SWIFTLINT) lint --fix --quiet
	swift format --in-place --parallel --recursive $(SWIFT_FILES)
	$(RUMDL) fmt --quiet .
