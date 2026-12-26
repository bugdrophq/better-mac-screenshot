.PHONY: setup tools hooks project open format lint test release dead-code check
APP := BetterMacScreenshot
PROJECT := $(APP).xcodeproj
XCODE := xcodebuild -quiet -project $(PROJECT) -scheme $(APP) -destination 'platform=macOS,arch=$(shell uname -m)'

setup: tools project hooks

tools:
	./scripts/install-tools

hooks:
	git config --local core.hooksPath .githooks

project:
	.tools/bin/xcodegen generate

open: project
	open $(PROJECT)

format:
	xcrun swift-format format --in-place --recursive App Tests

lint:
	xcrun swift-format lint --strict --recursive App Tests
	.tools/bin/swiftlint lint --strict --no-cache

test: project
	$(XCODE) -configuration Debug -derivedDataPath .build/debug test

release: project
	$(XCODE) -configuration Release -derivedDataPath .build/release COMPILER_INDEX_STORE_ENABLE=YES clean build

dead-code: release
	.tools/bin/periphery scan --project $(PROJECT) --schemes $(APP) --exclude-tests --skip-build \
		--index-store-path .build/release/Index.noindex/DataStore \
		--strict --disable-update-check --relative-results

check: distribution-tests lint test dead-code rollback-test

.PHONY: rollback-test
rollback-test:
	scripts/compare-rollback --self-test

.PHONY: distribution-tests
distribution-tests:
	python3 -B -m unittest discover -s scripts/distribution

.PHONY: prepare-release cut-release
prepare-release cut-release:
	python3 -B scripts/distribution/cut.py $(@:-release=)
