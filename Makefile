.PHONY: run stop update release build-package sync-cask format clean

LOCAL_SIGNING_ENV := SIGNING_MODE=dev
ZISLA_FIRST ?= 0
ZISLA_FRESH_START ?= 0
ZISLA_DEBUG_AI_ACCOUNT_BALANCE ?=
export ZISLA_DEBUG_AI_ACCOUNT_BALANCE
ZISLA_DEBUG_AI_INLINE_APPROVAL ?=
export ZISLA_DEBUG_AI_INLINE_APPROVAL
ZISLA_DEBUG_COLLAPSED_BUBBLES ?=
export ZISLA_DEBUG_COLLAPSED_BUBBLES
ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP ?=
export ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP
ZISLA_DEBUG_MOTION ?=
export ZISLA_DEBUG_MOTION
ZISLA_DEBUG_MODEL_UPDATE ?=
export ZISLA_DEBUG_MODEL_UPDATE
ZISLA_DEBUG_THIRD_PARTY_PLUGINS ?=
export ZISLA_DEBUG_THIRD_PARTY_PLUGINS
ZISLA_DEBUG_GLIDE_CURSOR ?=
export ZISLA_DEBUG_GLIDE_CURSOR
ZISLA_DEBUG_ISLAND_SCENERY ?=
export ZISLA_DEBUG_ISLAND_SCENERY
ZISLA_DEBUG_SETTINGS_WEATHER ?=
export ZISLA_DEBUG_SETTINGS_WEATHER

run update:
	@CONFIGURATION=debug ZISLA_FIRST="$(ZISLA_FIRST)" ZISLA_FRESH_START="$(ZISLA_FRESH_START)" $(LOCAL_SIGNING_ENV) mac/Scripts/dev-service.sh run

stop:
	@mac/Scripts/dev-service.sh stop

release:
	@CONFIGURATION=release ZISLA_FIRST="$(ZISLA_FIRST)" ZISLA_FRESH_START="$(ZISLA_FRESH_START)" $(LOCAL_SIGNING_ENV) mac/Scripts/dev-service.sh run

build-package:
	@mac/Scripts/build-package.sh

# VERSION is required. Add PUBLISH_TAP=true to push the cask to the Homebrew tap.
sync-cask:
	@mac/Scripts/sync-homebrew-cask.sh

format:
	@swiftformat mac --config .swiftformat --cache ignore

clean: stop
	@rm -rf outputs .impeccable .playwright-cli \
		mac/dist mac/.build mac/.swiftpm mac/DerivedData mac/.release-* \
		web/dist web/.playwright web/screenshots \
		training/__pycache__
	@find training -type d -name '__pycache__' -exec rm -rf {} + 2>/dev/null || true
	@find training -type f -name '*.py[cod]' -delete 2>/dev/null || true
