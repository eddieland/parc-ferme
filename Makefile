SIMULATOR ?= iPhone 17
SWIFT_FILES = App AppTests Widgets Packages
XCODEBUILD = xcodebuild -project ParcFerme.xcodeproj -scheme ParcFerme

.PHONY: project build test test-kit lint format

project: ## Write ParcFerme.xcodeproj from project.yml
	xcodegen generate --quiet

build: project ## Release build for a device, unsigned
	$(XCODEBUILD) build -derivedDataPath build/device -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -quiet

test: project ## Every test, in the simulator named by SIMULATOR
	$(XCODEBUILD) test -derivedDataPath build/simulator -destination 'platform=iOS Simulator,name=$(SIMULATOR)'

test-kit: ## Only the shared package's tests, on the Mac: seconds, no simulator
	swift test --package-path Packages/ParcFermeKit

lint: ## Check formatting and lint; changes nothing
	swift format lint --strict --parallel --recursive $(SWIFT_FILES)

format: ## Fix formatting in place
	swift format --in-place --parallel --recursive $(SWIFT_FILES)
