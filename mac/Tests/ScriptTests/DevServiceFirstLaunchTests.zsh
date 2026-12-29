#!/bin/zsh
set -euo pipefail
unset ZISLA_FRESH_START ZISLA_DEBUG_BUNDLE_ID CFFIXED_USER_HOME ZISLA_DEBUG_AI_MODEL_USAGE ZISLA_DEBUG_AI_ACCOUNT_BALANCE ZISLA_DEBUG_SHOW_CHARGE_TO_FULL ZISLA_DEBUG_IGNORE_KEYBOARD_STATS ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS
unset ZISLA_DEBUG_PET_ROTATION_SECONDS
unset ZISLA_DEBUG_USER_CARE_SECONDS
unset ZISLA_DEBUG_COLLAPSED_BUBBLES ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP ZISLA_DEBUG_DOWNLOAD_PROGRESS
unset ZISLA_DEBUG_MOTION
unset ZISLA_DEBUG_MODEL_UPDATE
unset ZISLA_DEBUG_THIRD_PARTY_PLUGINS
unset ZISLA_DEBUG_GLIDE_CURSOR
unset ZISLA_DEBUG_ISLAND_SCENERY ZISLA_DEBUG_SETTINGS_WEATHER

MAC_ROOT="${0:A:h:h:h}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-first-launch-tests.XXXXXX")"
function cleanup() {
  [[ "$TEMPORARY_ROOT" == "${TMPDIR%/}/zisla-first-launch-tests."* ]] || return
  [[ -d "$TEMPORARY_ROOT" ]] && find "$TEMPORARY_ROOT" -depth -delete
}
trap cleanup EXIT

TEST_ROOT="$TEMPORARY_ROOT/repository"
CAPTURE_FILE="$TEMPORARY_ROOT/invocations.txt"
mkdir -p "$TEST_ROOT/mac/Scripts"
cp "${MAC_ROOT:h}/Makefile" "$TEST_ROOT/Makefile"

# Source the real service but keep every runtime resource and command isolated.
cat > "$TEST_ROOT/mac/Scripts/dev-service.sh" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
source "$SOURCE_DEV_SERVICE"
ROOT="${0:A:h:h}"
APP_DIRECTORY="$TEST_TEMPORARY_ROOT/app"
APP="$APP_DIRECTORY/zisla-debug.app"
APP_BINARY="$APP/Contents/MacOS/zisla"
LAUNCH_AGENT="$TEST_TEMPORARY_ROOT/LaunchAgents/$SERVICE_LABEL.plist"
SERVICE_LOCK="$TEST_TEMPORARY_ROOT/cache/service.lock"
OUT_LOG="$TEST_TEMPORARY_ROOT/logs/stdout.log"
ERROR_LOG="$TEST_TEMPORARY_ROOT/logs/stderr.log"

function security() { print -u2 -- "Unexpected security call"; return 1 }
function mktemp() {
  [[ "${TEST_PROFILE_CREATION_FAILURE:-0}" != 1 ]] || return 1
  command mktemp "$@"
}
function service_is_loaded() { return 1 }
function matching_app_pids() { return 0 }
function wait_for_processes_to_exit() { return 0 }
function wait_for_service_to_run() { print -r -- "4242" }
function launchctl() {
  [[ "$#" == 3 && "$1" == bootstrap && "$2" == "$SERVICE_DOMAIN" && "$3" == "$LAUNCH_AGENT" ]] || return 1
  python3 - "$LAUNCH_AGENT" "$APP_BINARY" "$APP/Contents/Info.plist" "$TEST_TEMPORARY_ROOT" >> "$CAPTURE_FILE" <<'PYTHON'
import os
import plistlib
import sys
from pathlib import Path

with open(sys.argv[1], "rb") as source:
    agent = plistlib.load(source)
value = agent["EnvironmentVariables"]["ZISLA_FIRST"]
assert type(value) is str, "ZISLA_FIRST must be a plist string"
assert agent["EnvironmentVariables"]["ZISLA_DEBUG_SHOW_CHARGE_TO_FULL"] == (os.environ.get("ZISLA_DEBUG_SHOW_CHARGE_TO_FULL") or "0"), "Charge action display override must reach the launchd environment"
assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_IGNORE_KEYBOARD_STATS") == (os.environ.get("ZISLA_DEBUG_IGNORE_KEYBOARD_STATS") or "0"), "Keyboard statistics override must reach launchd and reset when removed"
assert agent["ProgramArguments"] == [sys.argv[2]], "launchd must launch the app binary directly"
assert agent["Label"] == "dev.wzz.zisla.debug", "debug service label must stay stable"
with open(sys.argv[3], "rb") as source:
    bundle = plistlib.load(source)["CFBundleIdentifier"]
home = agent["EnvironmentVariables"].get("CFFIXED_USER_HOME", "none")
if home != "none":
    assert Path(home).is_dir(), "Fresh profile must exist before launch"
    assert Path(home).parent == Path(sys.argv[4]) / "cache", "Profile must use the controlled cache directory"
    assert bundle == "dev.wzz.zisla.debug.fresh." + Path(home).suffix[1:], "Preferences and home must identify the same fresh launch"
    assert not any(Path(home).iterdir()), "Fresh launch must not copy existing data"
assert agent["KeepAlive"] == {"SuccessfulExit": False}, "Only abnormal exits must restart with the same launch environment"
if "TEST_EXPECT_DEBUG_MOTION" in os.environ:
    expected_motion = os.environ["TEST_EXPECT_DEBUG_MOTION"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_MOTION") == expected_motion, "Motion previews must reach only the requested debug launch"
if "TEST_EXPECT_COLLAPSED_BUBBLES" in os.environ:
    expected_bubbles = os.environ["TEST_EXPECT_COLLAPSED_BUBBLES"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_COLLAPSED_BUBBLES") == expected_bubbles, "Bubble fixtures must reach launchd and clear when removed"
if "TEST_EXPECT_BUBBLE_LOOP" in os.environ:
    expected_loop = os.environ["TEST_EXPECT_BUBBLE_LOOP"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP") == expected_loop, "Only an explicitly enabled debug bubble loop must reach launchd"
if "TEST_EXPECT_DOWNLOAD_PROGRESS" in os.environ:
    expected_progress = os.environ["TEST_EXPECT_DOWNLOAD_PROGRESS"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_DOWNLOAD_PROGRESS") == expected_progress, "Only the requested debug launch should preview download progress"
if "TEST_EXPECT_MODEL_UPDATE" in os.environ:
    expected_model_update = os.environ["TEST_EXPECT_MODEL_UPDATE"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_MODEL_UPDATE") == expected_model_update, "Only the requested debug launch should preview model updates"
if "TEST_EXPECT_THIRD_PARTY_PLUGINS" in os.environ:
    expected_third_party = os.environ["TEST_EXPECT_THIRD_PARTY_PLUGINS"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_THIRD_PARTY_PLUGINS") == expected_third_party, "Only the requested debug launch should preview third-party plugins"
if "TEST_EXPECT_GLIDE_CURSOR" in os.environ:
    expected_glide_cursor = os.environ["TEST_EXPECT_GLIDE_CURSOR"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_GLIDE_CURSOR") == expected_glide_cursor, "Only the requested debug launch should preview the Glider cursor"
if "TEST_EXPECT_PET_ROTATION" in os.environ:
    expected_interval = os.environ["TEST_EXPECT_PET_ROTATION"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_PET_ROTATION_SECONDS") == expected_interval, "Pet rotation seconds must reach launchd and clear on the next normal launch"
if "TEST_EXPECT_USER_CARE" in os.environ:
    expected_interval = os.environ["TEST_EXPECT_USER_CARE"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_USER_CARE_SECONDS") == expected_interval, "User care preview must reach launchd and clear on the next normal launch"
if "TEST_EXPECT_AI_BALANCE" in os.environ:
    expected_balance = os.environ["TEST_EXPECT_AI_BALANCE"]
    actual_balance = agent["EnvironmentVariables"].get("ZISLA_DEBUG_AI_ACCOUNT_BALANCE")
    assert actual_balance == (expected_balance or None), "The debug quota fixture must reach launchd exactly, or be removed when cleared"
if "TEST_EXPECT_AI_MODEL_USAGE" in os.environ:
    expected_usage = os.environ["TEST_EXPECT_AI_MODEL_USAGE"]
    actual_usage = agent["EnvironmentVariables"].get("ZISLA_DEBUG_AI_MODEL_USAGE")
    assert actual_usage == (expected_usage or None), "The model-usage fixture must reach launchd exactly and be removed when cleared"
if "TEST_EXPECT_TOOL_ERRORS" in os.environ:
    expected_errors = os.environ["TEST_EXPECT_TOOL_ERRORS"]
    actual_errors = agent["EnvironmentVariables"].get("ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS")
    assert actual_errors == (expected_errors or None), "The tool-error fixture must reach launchd exactly and be removed when cleared"
if "TEST_EXPECT_ISLAND_SCENERY" in os.environ:
    expected_scenery = os.environ["TEST_EXPECT_ISLAND_SCENERY"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_ISLAND_SCENERY") == expected_scenery, "Island scenery debug override must reach only requested debug launches"
if "TEST_EXPECT_SETTINGS_WEATHER" in os.environ:
    expected_weather = os.environ["TEST_EXPECT_SETTINGS_WEATHER"] or None
    assert agent["EnvironmentVariables"].get("ZISLA_DEBUG_SETTINGS_WEATHER") == expected_weather, "Settings weather debug override must reach only requested debug launches"
print(f"plist first={value} home={home} bundle={bundle}")
PYTHON
}

[[ "$#" == 1 && "$1" == run ]] || exit 1
print -r -- "script first=${ZISLA_FIRST-unset} fresh=${ZISLA_FRESH_START-unset} signing=${SIGNING_MODE-unset}" >> "$CAPTURE_FILE"
run_service_command "$@"
SCRIPT

cat > "$TEST_ROOT/mac/Scripts/build-app.sh" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
print -r -- "build debug=$DEBUG_BUILD configuration=${CONFIGURATION-unset} signing=$SIGNING_MODE identity=$CODE_SIGN_IDENTITY bundle=${ZISLA_DEBUG_BUNDLE_ID-unset}" >> "$CAPTURE_FILE"
mkdir -p "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS"
print -r -- '#!/bin/zsh' > "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS/zisla"
chmod +x "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS/zisla"
plutil -create xml1 "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string "${ZISLA_DEBUG_BUNDLE_ID:-dev.wzz.zisla.debug}" "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/Info.plist"
SCRIPT
chmod +x "$TEST_ROOT/mac/Scripts/dev-service.sh" "$TEST_ROOT/mac/Scripts/build-app.sh"

export CAPTURE_FILE
export SOURCE_DEV_SERVICE="$MAC_ROOT/Scripts/dev-service.sh"
export TEST_TEMPORARY_ROOT="$TEMPORARY_ROOT"
export CODE_SIGN_IDENTITY=TEST_STABLE_IDENTITY
tests_run=0

function expect_launch() {
  local description="$1"
  local input_value="$2"
  local plist_value="$3"
  shift 3
  local actual
  local expected="script first=$input_value fresh=0 signing=dev
build debug=true configuration=${TEST_EXPECT_CONFIGURATION:-debug} signing=dev identity=TEST_STABLE_IDENTITY bundle=dev.wzz.zisla.debug
plist first=$plist_value home=none bundle=dev.wzz.zisla.debug"

  : > "$CAPTURE_FILE"
  "$@" >/dev/null
  actual="$(<"$CAPTURE_FILE")"
  (( tests_run += 1 ))
  if [[ "$actual" != "$expected" ]]; then
    print -u2 -r -- "FAIL: $description"
    print -u2 -r -- "expected: $expected"
    print -u2 -r -- "actual:   $actual"
    exit 1
  fi
}

for target in run update; do
  expect_launch "$target forwards environment 1" 1 1 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_FIRST=1 make -C "$TEST_ROOT" "$target"
  expect_launch "$target forwards command-line 1" 1 1 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" "$target" ZISLA_FIRST=1
  expect_launch "$target forwards explicit 0" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" "$target" ZISLA_FIRST=0
  expect_launch "$target defaults to 0" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" "$target"
  expect_launch "$target enables before reset" 1 1 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_FIRST=1 make -C "$TEST_ROOT" "$target"
  expect_launch "$target resets previous 1 to default 0" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" "$target"
  for invalid_value in '' 01 true 2; do
    expect_launch "$target normalizes '$invalid_value' to 0" "$invalid_value" 0 \
      env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" "$target" "ZISLA_FIRST=$invalid_value"
  done
done

TEST_EXPECT_CONFIGURATION=release expect_launch "release uses optimized compilation with the same local identity and home" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" release
expect_launch "update returns to debug compilation with the same local identity and home" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" update

TEST_EXPECT_DEBUG_MOTION=updates expect_launch "run forwards the update motion preview" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST ZISLA_DEBUG_MOTION=updates make -C "$TEST_ROOT" run
TEST_EXPECT_DEBUG_MOTION=onboarding expect_launch "update opens the onboarding motion preview" 0 1 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" update ZISLA_DEBUG_MOTION=onboarding
for target in run update; do
  TEST_EXPECT_DEBUG_MOTION=processing expect_launch "$target forwards the processing animation preview" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST ZISLA_DEBUG_MOTION=processing make -C "$TEST_ROOT" "$target"
done
TEST_EXPECT_DEBUG_MOTION='' TEST_EXPECT_CONFIGURATION=release expect_launch "release ignores processing previews" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST ZISLA_DEBUG_MOTION=processing make -C "$TEST_ROOT" release
TEST_EXPECT_DEBUG_MOTION='' expect_launch "update clears the previous motion preview" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" update
TEST_EXPECT_DEBUG_MOTION='' expect_launch "update ignores an unknown motion preview" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST make -C "$TEST_ROOT" update ZISLA_DEBUG_MOTION=invalid
TEST_EXPECT_DEBUG_MOTION='' TEST_EXPECT_CONFIGURATION=release expect_launch "release ignores motion previews" 0 0 \
  env -u MAKEFLAGS -u MFLAGS -u ZISLA_FIRST ZISLA_DEBUG_MOTION=onboarding make -C "$TEST_ROOT" release

function expect_fixture_launch() {
  local expectation_variable="$1"
  local description="$2"
  local expected="$3"
  shift 3
  if ! env "$expectation_variable=$expected" "$@" >/dev/null; then
    print -u2 -r -- "FAIL: $description"
    exit 1
  fi
  [[ ! -e "$TEST_ROOT/SHOULD_NOT_EXIST" ]] || {
    print -u2 -r -- "FAIL: a debug fixture must not execute shell substitutions"
    exit 1
  }
  (( tests_run += 1 ))
}

expect_fixture_launch TEST_EXPECT_PET_ROTATION "run forwards pet rotation from the environment" 5 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_PET_ROTATION "update replaces the pet rotation interval" 10 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_PET_ROTATION_SECONDS=10
expect_fixture_launch TEST_EXPECT_PET_ROTATION "update clears the previous pet rotation interval" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update

expect_fixture_launch TEST_EXPECT_USER_CARE "run forwards the care preview interval" 3 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_USER_CARE_SECONDS=3 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_USER_CARE "update replaces the care preview interval" 5 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_USER_CARE_SECONDS=5
expect_fixture_launch TEST_EXPECT_USER_CARE "update clears the care preview interval" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update

expect_fixture_launch TEST_EXPECT_BUBBLE_LOOP "release ignores the debug bubble loop" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make -C "$TEST_ROOT" release

expect_fixture_launch TEST_EXPECT_DOWNLOAD_PROGRESS "run previews download progress" 1 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_DOWNLOAD_PROGRESS "update clears the download preview" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_DOWNLOAD_PROGRESS "update accepts the download preview from make" 1 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_DOWNLOAD_PROGRESS=1
expect_fixture_launch TEST_EXPECT_DOWNLOAD_PROGRESS "update ignores invalid download previews" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_DOWNLOAD_PROGRESS=true make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_DOWNLOAD_PROGRESS "release ignores the download preview" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make -C "$TEST_ROOT" release

expect_fixture_launch TEST_EXPECT_MODEL_UPDATE "run previews model updates" 1 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_MODEL_UPDATE=1 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_MODEL_UPDATE "update clears the model update preview" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_MODEL_UPDATE "update accepts the model update preview from make" 1 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_MODEL_UPDATE=1
expect_fixture_launch TEST_EXPECT_MODEL_UPDATE "update ignores invalid model update previews" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_MODEL_UPDATE=true make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_MODEL_UPDATE "release ignores the model update preview" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_MODEL_UPDATE=1 make -C "$TEST_ROOT" release

expect_fixture_launch TEST_EXPECT_THIRD_PARTY_PLUGINS "run previews third-party plugins" 1 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_THIRD_PARTY_PLUGINS=1 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_THIRD_PARTY_PLUGINS "update clears the third-party plugin preview" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_THIRD_PARTY_PLUGINS "update accepts the third-party plugin preview from make" 1 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_THIRD_PARTY_PLUGINS=1
expect_fixture_launch TEST_EXPECT_THIRD_PARTY_PLUGINS "update ignores invalid third-party plugin previews" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_THIRD_PARTY_PLUGINS=true make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_THIRD_PARTY_PLUGINS "release ignores the third-party plugin preview" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_THIRD_PARTY_PLUGINS=1 make -C "$TEST_ROOT" release

expect_fixture_launch TEST_EXPECT_GLIDE_CURSOR "run previews the Glider cursor" 1 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_GLIDE_CURSOR=1 make -C "$TEST_ROOT" run
expect_fixture_launch TEST_EXPECT_GLIDE_CURSOR "update clears the Glider cursor preview" '' \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_GLIDE_CURSOR "update accepts the Glider cursor preview from make" 1 \
  env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" update ZISLA_DEBUG_GLIDE_CURSOR=1
expect_fixture_launch TEST_EXPECT_GLIDE_CURSOR "update ignores invalid Glider cursor previews" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_GLIDE_CURSOR=true make -C "$TEST_ROOT" update
expect_fixture_launch TEST_EXPECT_GLIDE_CURSOR "release ignores the Glider cursor preview" '' \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_GLIDE_CURSOR=1 make -C "$TEST_ROOT" release

for target in run update; do
  expect_fixture_launch TEST_EXPECT_BUBBLE_LOOP "$target forwards the debug bubble loop" '1' \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1
  expect_fixture_launch TEST_EXPECT_BUBBLE_LOOP "$target clears the debug bubble loop by default" '' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_COLLAPSED_BUBBLES "$target forwards bubble fixtures" '1' \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_COLLAPSED_BUBBLES "$target forwards detailed bubble fixtures" 'detailed' \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed
  expect_fixture_launch TEST_EXPECT_COLLAPSED_BUBBLES "$target clears bubble fixtures" '' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_COLLAPSED_BUBBLES make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_BALANCE "$target forwards environment quota" 'codex:20:10,claude:0' \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_AI_ACCOUNT_BALANCE=codex:20:10,claude:0 make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_BALANCE "$target forwards make quota" 'codex:10:70' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_AI_ACCOUNT_BALANCE make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_AI_ACCOUNT_BALANCE=codex:10:70
  expect_fixture_launch TEST_EXPECT_AI_BALANCE "$target preserves literal fixture text" 'invalid; $(touch SHOULD_NOT_EXIST)' \
    env -u MAKEFLAGS -u MFLAGS 'ZISLA_DEBUG_AI_ACCOUNT_BALANCE=invalid; $(touch SHOULD_NOT_EXIST)' make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_BALANCE "$target clears a previous quota fixture" '' \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_AI_ACCOUNT_BALANCE=
  expect_fixture_launch TEST_EXPECT_AI_BALANCE "$target defaults to real readings after fixture removal" '' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_AI_ACCOUNT_BALANCE make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_MODEL_USAGE "$target forwards environment model usage" 'codex:gpt-6.1-sol:120000:18000,claude:claude-opus:85000:12000:1' \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_AI_MODEL_USAGE=codex:gpt-6.1-sol:120000:18000,claude:claude-opus:85000:12000:1 make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_MODEL_USAGE "$target forwards make model usage" 'codex:gpt-6.1-sol:100:20:2' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_AI_MODEL_USAGE make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_AI_MODEL_USAGE=codex:gpt-6.1-sol:100:20:2
  expect_fixture_launch TEST_EXPECT_AI_MODEL_USAGE "$target preserves literal fixture text" 'invalid; $(touch SHOULD_NOT_EXIST)' \
    env -u MAKEFLAGS -u MFLAGS 'ZISLA_DEBUG_AI_MODEL_USAGE=invalid; $(touch SHOULD_NOT_EXIST)' make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_AI_MODEL_USAGE "$target clears previous model usage" '' \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_AI_MODEL_USAGE=
  expect_fixture_launch TEST_EXPECT_AI_MODEL_USAGE "$target defaults to real usage after fixture removal" '' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_AI_MODEL_USAGE make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_TOOL_ERRORS "$target forwards tool errors from the environment" '1' \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS=1 make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_TOOL_ERRORS "$target forwards tool errors from make" '1' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS=1
  expect_fixture_launch TEST_EXPECT_TOOL_ERRORS "$target safely preserves tool error values" 'invalid; $(touch SHOULD_NOT_EXIST)' \
    env -u MAKEFLAGS -u MFLAGS 'ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS=invalid; $(touch SHOULD_NOT_EXIST)' make -C "$TEST_ROOT" "$target"
  expect_fixture_launch TEST_EXPECT_TOOL_ERRORS "$target clears tool errors explicitly" '' \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS=
  expect_fixture_launch TEST_EXPECT_TOOL_ERRORS "$target clears tool errors on the next launch" '' \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS make -C "$TEST_ROOT" "$target"
done

for target in run update; do
  expect_launch "$target forwards charge display environment" 0 0 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_SHOW_CHARGE_TO_FULL=1 make -C "$TEST_ROOT" "$target"
  expect_launch "$target forwards charge display make override" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_SHOW_CHARGE_TO_FULL \
      make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_SHOW_CHARGE_TO_FULL=1
  expect_launch "$target clears previous charge display override" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_SHOW_CHARGE_TO_FULL make -C "$TEST_ROOT" "$target"
  for value in '' 0 true 01 ' 1' '1 '; do
    expect_launch "$target preserves charge display value '$value' for the app to validate" 0 0 \
      env -u MAKEFLAGS -u MFLAGS "ZISLA_DEBUG_SHOW_CHARGE_TO_FULL=$value" make -C "$TEST_ROOT" "$target"
  done
done

for target in run update; do
  TEST_EXPECT_ISLAND_SCENERY=christmas TEST_EXPECT_SETTINGS_WEATHER=frost \
    expect_launch "$target forwards island scenery and weather debug overrides" 0 0 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_ISLAND_SCENERY=christmas ZISLA_DEBUG_SETTINGS_WEATHER=frost make -C "$TEST_ROOT" "$target"
  TEST_EXPECT_ISLAND_SCENERY=2026-12-25 TEST_EXPECT_SETTINGS_WEATHER=snow \
    expect_launch "$target forwards scenery and weather make overrides" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_ISLAND_SCENERY -u ZISLA_DEBUG_SETTINGS_WEATHER \
      make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_ISLAND_SCENERY=2026-12-25 ZISLA_DEBUG_SETTINGS_WEATHER=snow
  TEST_EXPECT_ISLAND_SCENERY='' TEST_EXPECT_SETTINGS_WEATHER='' \
    expect_launch "$target clears scenery and weather overrides when unset or empty" 0 0 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_ISLAND_SCENERY= ZISLA_DEBUG_SETTINGS_WEATHER= make -C "$TEST_ROOT" "$target"
done
TEST_EXPECT_CONFIGURATION=release TEST_EXPECT_ISLAND_SCENERY='' TEST_EXPECT_SETTINGS_WEATHER='' \
  expect_launch "release omits island scenery and weather debug overrides" 0 0 \
  env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_ISLAND_SCENERY=christmas ZISLA_DEBUG_SETTINGS_WEATHER=frost make -C "$TEST_ROOT" release

for target in run update; do
  expect_launch "$target forwards keyboard statistics environment" 0 0 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_IGNORE_KEYBOARD_STATS=1 make -C "$TEST_ROOT" "$target"
  expect_launch "$target forwards keyboard statistics make override" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_IGNORE_KEYBOARD_STATS \
      make -C "$TEST_ROOT" "$target" ZISLA_DEBUG_IGNORE_KEYBOARD_STATS=1
  expect_launch "$target clears previous keyboard statistics override" 0 0 \
    env -u MAKEFLAGS -u MFLAGS -u ZISLA_DEBUG_IGNORE_KEYBOARD_STATS make -C "$TEST_ROOT" "$target"
  for value in '' 0 true 01 ' 1' '1 '; do
    expect_launch "$target preserves keyboard statistics value '$value' for the app to validate" 0 0 \
      env -u MAKEFLAGS -u MFLAGS "ZISLA_DEBUG_IGNORE_KEYBOARD_STATS=$value" make -C "$TEST_ROOT" "$target"
  done
done

function expect_fresh_launch() {
  local description="$1"
  shift
  : > "$CAPTURE_FILE"
  "$@" > "$TEMPORARY_ROOT/launch-output.txt"
  python3 - "$CAPTURE_FILE" "$TEMPORARY_ROOT/launch-output.txt" "$description" <<'PYTHON'
from pathlib import Path
import re
import sys

capture = Path(sys.argv[1]).read_text().splitlines()
assert len(capture) == 3, f"{sys.argv[3]}: expected one build and launch"
assert capture[0] == "script first=0 fresh=1 signing=dev", capture
bundle = capture[1].split("bundle=")[1]
assert re.fullmatch(r"dev\.wzz\.zisla\.debug\.fresh\.[A-Za-z0-9-]+", bundle), capture
assert capture[1] == f"build debug=true configuration=debug signing=dev identity=TEST_STABLE_IDENTITY bundle={bundle}", capture
assert capture[2].startswith("plist first=1 home="), "Fresh launch must force onboarding even with ZISLA_FIRST=0"
home = capture[2].split("home=")[1].split(" bundle=")[0]
assert home in Path(sys.argv[2]).read_text(), "Print the isolated profile location for the developer"
PYTHON
  (( tests_run += 1 ))
}

for target in run update; do
  expect_fresh_launch "$target accepts environment override" \
    env -u MAKEFLAGS -u MFLAGS ZISLA_FRESH_START=1 make -C "$TEST_ROOT" "$target"
  first_fresh_capture="$(<"$CAPTURE_FILE")"
  expect_fresh_launch "$target accepts make override" \
    env -u MAKEFLAGS -u MFLAGS make -C "$TEST_ROOT" "$target" ZISLA_FRESH_START=1 ZISLA_FIRST=0
  [[ "$(<"$CAPTURE_FILE")" != "$first_fresh_capture" ]] || {
    print -u2 -r -- "FAIL: repeated fresh runs must use different homes and preference domains"
    exit 1
  }
  (( tests_run += 1 ))
  expect_launch "$target restores regular debug identity and home" 0 0 \
    env -u MAKEFLAGS -u MFLAGS ZISLA_DEBUG_BUNDLE_ID=dev.wzz.zisla.debug.fresh.stale \
      make -C "$TEST_ROOT" "$target"
  for invalid_value in '' 0 01 true 2 ' 1' '1 '; do
    : > "$CAPTURE_FILE"
    env -u MAKEFLAGS -u MFLAGS "ZISLA_FRESH_START=$invalid_value" make -C "$TEST_ROOT" "$target" >/dev/null
    [[ "$(tail -n 1 "$CAPTURE_FILE")" == "plist first=0 home=none bundle=dev.wzz.zisla.debug" ]] || {
      print -u2 -r -- "FAIL: invalid fresh override '$invalid_value' must preserve the regular profile"
      exit 1
    }
    (( tests_run += 1 ))
  done
done

previous_agent="$(<"$TEMPORARY_ROOT/LaunchAgents/dev.wzz.zisla.debug.plist")"
previous_app="$(<"$TEMPORARY_ROOT/app/zisla-debug.app/Contents/Info.plist")"
: > "$CAPTURE_FILE"
if env -u MAKEFLAGS -u MFLAGS TEST_PROFILE_CREATION_FAILURE=1 ZISLA_FRESH_START=1 \
    make -C "$TEST_ROOT" run >/dev/null 2>&1; then
  print -u2 -r -- "FAIL: inability to create a profile must fail the fresh run"
  exit 1
fi
[[ "$(<"$CAPTURE_FILE")" == "script first=0 fresh=1 signing=dev" && \
  "$(<"$TEMPORARY_ROOT/LaunchAgents/dev.wzz.zisla.debug.plist")" == "$previous_agent" && \
  "$(<"$TEMPORARY_ROOT/app/zisla-debug.app/Contents/Info.plist")" == "$previous_app" ]] || {
  print -u2 -r -- "FAIL: profile creation failure must leave the existing service and app untouched"
  exit 1
}
(( tests_run += 1 ))

print -r -- "PASS: $tests_run first-launch service tests"
