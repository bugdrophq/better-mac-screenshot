.PHONY: setup tools hooks project open format lint test release dead-code check
APP := BetterMacScreenshot
PROJECT := $(APP).xcodeproj
XCODE := xcodebuild -quiet -project $(PROJECT) -scheme $(APP) -destination 'platform=macOS,arch=$(shell uname -m)'

# Only the Quality workflow opts into phase reporting.
phase = $(if $(filter 1,$(QUALITY_TIMING)),python3 -B scripts/quality.py $(1))

setup: tools project hooks

tools:
	./scripts/install-tools

hooks:
	git config --local core.hooksPath .githooks

project:
	$(call phase,project) .tools/bin/xcodegen generate

open: project
	open $(PROJECT)

format:
	xcrun swift-format format --in-place --recursive App Tests

lint:
	$(call phase,format) xcrun swift-format lint --strict --recursive App Tests
	$(call phase,lint) .tools/bin/swiftlint lint --strict --no-cache

test: project
	$(call phase,test) $(XCODE) -configuration Debug -derivedDataPath .build/debug test

release: project
	$(call phase,release) $(XCODE) -configuration Release -derivedDataPath .build/release COMPILER_INDEX_STORE_ENABLE=YES clean build

dead-code: release
	$(call phase,periphery) .tools/bin/periphery scan --project $(PROJECT) --schemes $(APP) --exclude-tests --skip-build \
		--index-store-path .build/release/Index.noindex/DataStore \
		--strict --disable-update-check --relative-results

check: distribution-tests lint test dead-code

.PHONY: distribution-tests
distribution-tests:
	$(call phase,distribution) python3 -B -m unittest discover -s scripts/distribution

.PHONY: prepare-release cut-release
prepare-release cut-release:
	python3 -B scripts/distribution/cut.py $(@:-release=)
