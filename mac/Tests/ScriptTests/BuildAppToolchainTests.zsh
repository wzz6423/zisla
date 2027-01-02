#!/bin/zsh
set -euo pipefail
unset ZISLA_DEBUG_BUNDLE_ID CONFIGURATION DEBUG_BUILD

ROOT="${0:A:h:h:h}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-build-app-toolchain-tests.XXXXXX")"
function cleanup() {
  [[ "$TEMPORARY_ROOT" == "${TMPDIR%/}/zisla-build-app-toolchain-tests."* ]] || return
  [[ -d "$TEMPORARY_ROOT" ]] && find "$TEMPORARY_ROOT" -depth -delete
}
trap cleanup EXIT

TEST_ROOT="$TEMPORARY_ROOT/project"
FAKE_BIN="$TEMPORARY_ROOT/bin"
CLT_DEVELOPER="$TEMPORARY_ROOT/CommandLineTools"
XCODE_APP="$TEMPORARY_ROOT/Xcode.app"
XCODE_DEVELOPER="$XCODE_APP/Contents/Developer"
CAPTURE_FILE="$TEMPORARY_ROOT/developer-directory.txt"
CODESIGN_CAPTURE_FILE="$TEMPORARY_ROOT/codesign-arguments.txt"
CODESIGN_STATE_FILE="$TEMPORARY_ROOT/codesign-state.txt"
FAKE_KEYCHAIN="$TEMPORARY_ROOT/zisla-release-signing.keychain-db"

mkdir -p "$TEST_ROOT/Scripts" "$TEST_ROOT/Resources" "$FAKE_BIN" \
  "$XCODE_DEVELOPER/Toolchains/XcodeDefault.xctoolchain/usr/bin" \
  "$XCODE_DEVELOPER/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins"
cp "$ROOT/Scripts/build-app.sh" "$TEST_ROOT/Scripts/build-app.sh"
cat > "$TEST_ROOT/Scripts/build-glider.sh" <<'SCRIPT'
[[ "$1" == */glider && -d "$2/Frameworks" && -d "$2/MacOS" && -d "$2/Resources" ]]
SCRIPT
touch "$XCODE_DEVELOPER/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
touch "$XCODE_DEVELOPER/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib"
chmod +x "$XCODE_DEVELOPER/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift"
cp "$ROOT/Resources/Info.plist" "$TEST_ROOT/Resources/Info.plist"
cp "$ROOT/Resources/PluginDirectory.json" "$TEST_ROOT/Resources/PluginDirectory.json"
cp "$ROOT/Resources/cnvsrc2025.onnx" "$TEST_ROOT/Resources/cnvsrc2025.onnx"
ditto "$ROOT/Resources/Orbit" "$TEST_ROOT/Resources/Orbit"
print -r -- day > "$TEST_ROOT/Resources/AppIcon.icns"
print -r -- night > "$TEST_ROOT/Resources/AppIconNight.icns"

cat > "$FAKE_BIN/xcrun" <<'SCRIPT'
#!/bin/zsh
print -r -- 27.0
SCRIPT

cat > "$FAKE_BIN/vtool" <<'SCRIPT'
#!/bin/zsh
if [[ "${FAKE_VTOOL_LINKED_SDK:-27.0}" == "27.0" ]]; then
  print -r -- "      sdk 27.0"
else
  print -r -- "      sdk 14.0"
fi
SCRIPT

cat > "$FAKE_BIN/xcode-select" <<'SCRIPT'
#!/bin/zsh
print -r -- "$FAKE_CLT_DEVELOPER"
SCRIPT

cat > "$FAKE_BIN/mdfind" <<'SCRIPT'
#!/bin/zsh
print -r -- "$FAKE_XCODE_APP"
SCRIPT

cat > "$FAKE_BIN/swift" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
arguments=("$@")
scratch_path=""
[[ "$*" == *"-Xswiftc -DSWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE"* ]] || {
  print -u2 -r -- "missing hand-built app resource-bundle compile condition"
  exit 1
}
expected_configuration="${FAKE_EXPECTED_CONFIGURATION:-}"
if [[ -z "$expected_configuration" ]]; then
  expected_configuration=release
  [[ "${DEBUG_BUILD:-false}" != true ]] || expected_configuration=debug
fi
if [[ "$*" != *"-c $expected_configuration"* ]]; then
  print -u2 -r -- "expected $expected_configuration compilation for DEBUG_BUILD=${DEBUG_BUILD:-false} CONFIGURATION=${CONFIGURATION:-default}"
  exit 1
fi
for (( index = 1; index <= ${#arguments[@]}; index += 1 )); do
  if [[ "${arguments[index]}" == "--scratch-path" ]]; then
    scratch_path="${arguments[index + 1]}"
    break
  fi
done
[[ -n "$scratch_path" ]] || {
  print -u2 -r -- "missing --scratch-path"
  exit 1
}
bin_directory="$scratch_path/out/Products/Release"
if [[ "$*" == *"--show-bin-path"* ]]; then
  print -r -- "$bin_directory"
else
  print -r -- "$DEVELOPER_DIR" > "$FAKE_CAPTURE_FILE"
  if [[ "$*" == *"--product zislactl"* ]]; then
    mkdir -p "$bin_directory"
    print -r -- swift-signed > "$bin_directory/zislactl"
  else
    rm -rf "$bin_directory/zisla_Zisla.bundle"
    mkdir -p "$bin_directory"
    print -r -- swift-signed > "$bin_directory/zisla"
    mkdir -p "$bin_directory/zisla_KeyboardKit.bundle" \
      "$bin_directory/zisla_ZislaKit.bundle/Contents/Resources/Pomodoro" \
      "$bin_directory/zisla_Zisla.bundle/Contents/Resources"
    print -r -- pomodoro-complete > \
      "$bin_directory/zisla_ZislaKit.bundle/Contents/Resources/Pomodoro/pomodoro-complete.m4a"
    portrait_bundle="$bin_directory/zisla_Zisla.bundle"
    portrait_library="$portrait_bundle/Contents/Resources/RecordingPortraitKernels.metallib"
    [[ "${FAKE_PORTRAIT_LIBRARY_LAYOUT:-nested}" == flat ]] && portrait_library="$portrait_bundle/RecordingPortraitKernels.metallib"
    case "${FAKE_PORTRAIT_LIBRARY_STATE:-valid}" in
      valid) print -r -- portrait-kernels > "$portrait_library" ;;
      missing) ;;
      empty) touch "$portrait_library" ;;
      duplicate)
        print -r -- portrait-kernels > "$portrait_library"
        print -r -- duplicate > "$portrait_bundle/RecordingPortraitKernels.metallib"
        ;;
    esac
  fi
fi
SCRIPT

cat > "$FAKE_BIN/lipo" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
arguments=("$@")
for (( index = 1; index <= ${#arguments[@]}; index += 1 )); do
  if [[ "${arguments[index]}" == "-output" ]]; then
    touch "${arguments[index + 1]}"
    exit 0
  fi
done
print -u2 -r -- "missing lipo output"
exit 1
SCRIPT

cat > "$FAKE_BIN/install_name_tool" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
[[ "$(<"$3")" == unsigned ]] || {
  print -u2 -r -- "install_name_tool ran before the executable signature was removed"
  exit 1
}
print -r -- "$1 $2" > "$3"
SCRIPT

cat > "$FAKE_BIN/codesign" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
if [[ "$1" == --remove-signature ]]; then
  print -r -- unsigned > "$2"
  exit 0
fi
if [[ "$*" == *"--sign"* ]]; then
  print -r -- "$*" > "$FAKE_CODESIGN_CAPTURE_FILE"
  if [[ "$*" == *"--sign -"* ]]; then
    print -r -- adhoc > "$FAKE_CODESIGN_STATE_FILE"
  else
    print -r -- certificate > "$FAKE_CODESIGN_STATE_FILE"
  fi
fi
if [[ "$*" == *"-dv"* ]]; then
  if [[ "$(<"$FAKE_CODESIGN_STATE_FILE")" == adhoc ]]; then
    print -u2 -r -- "Signature=adhoc"
    print -u2 -r -- "TeamIdentifier=not set"
  else
    print -u2 -r -- "Authority=zisla Release Signing"
    print -u2 -r -- "TeamIdentifier=not set"
  fi
elif [[ "$*" == *"-d -r-"* ]]; then
  print -u2 -r -- 'designated => identifier "zisla" and certificate root = H"test"'
fi
exit 0
SCRIPT

chmod +x "$FAKE_BIN"/*

function expect_architecture_failure() {
  local architectures="$1"
  local expected_message="$2"
  local output

  if output="$(
    PATH="$FAKE_BIN:$PATH" \
      FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
      FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
      FAKE_XCODE_APP="$XCODE_APP" \
      BUILD_ARCHITECTURES="$architectures" \
      CODE_SIGN_IDENTITY=- \
      OUTPUT_DIRECTORY="$TEMPORARY_ROOT/invalid-output" \
      SIGNING_MODE=adhoc \
      "$TEST_ROOT/Scripts/build-app.sh" 2>&1
  )"; then
    print -u2 -r -- "FAIL: invalid architecture list '$architectures' was accepted"
    exit 1
  fi
  if [[ "$output" != *"$expected_message"* ]]; then
    print -u2 -r -- "FAIL: invalid architecture list '$architectures' reported the wrong error"
    print -u2 -r -- "expected message: $expected_message"
    print -u2 -r -- "actual:           $output"
    exit 1
  fi
}

expect_architecture_failure \
  "   " \
  "BUILD_ARCHITECTURES must contain at least one architecture"
expect_architecture_failure \
  "arm64e" \
  "unsupported architecture: arm64e"
expect_architecture_failure \
  "arm64 arm64" \
  "duplicate architecture: arm64"

(
  unset DEVELOPER_DIR VERSION BUILD_NUMBER
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    BUILD_ARCHITECTURES='arm64 x86_64' \
    CODE_SIGN_IDENTITY=- \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/output" \
    SIGNING_MODE=adhoc \
    "$TEST_ROOT/Scripts/build-app.sh" >/dev/null
)

[[ "$(<"$CAPTURE_FILE")" == "$XCODE_DEVELOPER" ]] || {
  print -u2 -r -- "FAIL: build-app did not switch from Command Line Tools to full Xcode"
  exit 1
}
[[ -x "$TEMPORARY_ROOT/output/zisla.app/Contents/MacOS/zisla" ]] || {
  print -u2 -r -- "FAIL: build-app did not produce the app binary"
  exit 1
}
[[ -x "$TEMPORARY_ROOT/output/zisla.app/Contents/Helpers/zislactl" ]] || {
  print -u2 -r -- "FAIL: build-app did not bundle zislactl"
  exit 1
}
RELEASE_PLIST="$TEMPORARY_ROOT/output/zisla.app/Contents/Info.plist"
[[ "$(plutil -extract CFBundleShortVersionString raw -o - "$RELEASE_PLIST")" == "unknow" ]] || {
  print -u2 -r -- "FAIL: an unset VERSION did not render unknow"
  exit 1
}
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$RELEASE_PLIST")" == "dev.wzz.zisla" ]] || {
  print -u2 -r -- "FAIL: release Bundle ID was not rendered"
  exit 1
}
[[ "$(plutil -extract CFBundleDisplayName raw -o - "$RELEASE_PLIST")" == "zisla" ]] || {
  print -u2 -r -- "FAIL: release display name was not rendered"
  exit 1
}
[[ "$(plutil -extract ZislaApplicationSupportDirectory raw -o - "$RELEASE_PLIST")" == "zisla" ]] || {
  print -u2 -r -- "FAIL: release application support directory was not rendered"
  exit 1
}
for architecture in arm64 x86_64; do
  [[ -f "$TEST_ROOT/.build/$architecture/out/Products/Release/zisla" ]] || {
    print -u2 -r -- "FAIL: build-app did not isolate $architecture build output"
    exit 1
  }
done

if output="$(
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    FAKE_VTOOL_LINKED_SDK=14.0 \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY=- \
    SIGNING_MODE=adhoc \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/stale-sdk-output" \
    "$TEST_ROOT/Scripts/build-app.sh" 2>&1
)"; then
  print -u2 -r -- "FAIL: build-app accepted a binary linked against the wrong SDK version"
  exit 1
fi
[[ "$output" == *"the app would run with legacy window chrome"* ]] || {
  print -u2 -r -- "FAIL: wrong linked SDK version did not report the compatibility-mode error"
  print -u2 -r -- "$output"
  exit 1
}

SPARKLE_FIXTURE="$TEST_ROOT/Vendor/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
mkdir -p "$SPARKLE_FIXTURE/Updater.app/Contents/MacOS"
install -m 0755 /dev/null "$SPARKLE_FIXTURE/Updater.app/Contents/MacOS/Updater"
(
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    DEBUG_BUILD=true \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY=- \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/output" \
    "$TEST_ROOT/Scripts/build-app.sh" >/dev/null
)

DEBUG_APP="$TEMPORARY_ROOT/output/zisla-debug.app"
DEBUG_PLIST="$DEBUG_APP/Contents/Info.plist"
[[ "$(<"$DEBUG_APP/Contents/MacOS/zisla")" == '-add_rpath @executable_path/../Frameworks' && \
  "$(<"$TEST_ROOT/.build/arm64/out/Products/Release/zisla")" == swift-signed ]] || {
  print -u2 -r -- "FAIL: only the packaged executable should receive the Sparkle rpath"
  exit 1
}
rm -rf "$SPARKLE_FIXTURE"
[[ -x "$DEBUG_APP/Contents/MacOS/zisla" ]] || {
  print -u2 -r -- "FAIL: debug build did not produce the app binary"
  exit 1
}
[[ -x "$DEBUG_APP/Contents/Helpers/zislactl" ]] || {
  print -u2 -r -- "FAIL: debug build did not bundle zislactl"
  exit 1
}
[[ -d "$TEMPORARY_ROOT/output/zisla.app" ]] || {
  print -u2 -r -- "FAIL: debug build removed the release app"
  exit 1
}
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$DEBUG_PLIST")" == "dev.wzz.zisla.debug" ]] || {
  print -u2 -r -- "FAIL: debug Bundle ID was not rendered"
  exit 1
}
[[ "$(plutil -extract CFBundleDisplayName raw -o - "$DEBUG_PLIST")" == "zisla-debug" ]] || {
  print -u2 -r -- "FAIL: debug display name was not rendered"
  exit 1
}
[[ "$(plutil -extract ZislaApplicationSupportDirectory raw -o - "$DEBUG_PLIST")" == "zisla-debug" ]] || {
  print -u2 -r -- "FAIL: debug application support directory was not rendered"
  exit 1
}
cmp -s "$TEST_ROOT/Resources/AppIconNight.icns" "$DEBUG_APP/Contents/Resources/AppIcon.icns" || {
  print -u2 -r -- "FAIL: debug build did not use the night icon"
  exit 1
}
cmp -s "$DEBUG_APP/Contents/Resources/AppIcon.icns" "$DEBUG_APP/Contents/Resources/AppIconNight.icns" || {
  print -u2 -r -- "FAIL: debug icon resources are inconsistent"
  exit 1
}
for app in "$TEMPORARY_ROOT/output/zisla.app" "$DEBUG_APP"; do
  cmp -s "$TEST_ROOT/Resources/cnvsrc2025.onnx" "$app/Contents/Resources/cnvsrc2025.onnx" || {
    print -u2 -r -- "FAIL: build-app did not package the LipSense Mandarin graph"
    exit 1
  }
  cmp -s "$TEST_ROOT/Resources/PluginDirectory.json" "$app/Contents/Resources/PluginDirectory.json" || {
    print -u2 -r -- "FAIL: build-app did not package the plugin directory"
    exit 1
  }
  cmp -s "$TEST_ROOT/Resources/Orbit/bots/official.json" "$app/Contents/Resources/Orbit/bots/official.json" || {
    print -u2 -r -- "FAIL: build-app did not package Orbit resources"
    exit 1
  }
  cmp -s \
    "$TEST_ROOT/.build/arm64/out/Products/Release/zisla_Zisla.bundle/Contents/Resources/RecordingPortraitKernels.metallib" \
    "$app/Contents/Resources/RecordingPortraitKernels.metallib" || {
      print -u2 -r -- "FAIL: build-app did not package the recording portrait kernels"
      exit 1
    }
  cmp -s \
    "$TEST_ROOT/.build/arm64/out/Products/Release/zisla_ZislaKit.bundle/Contents/Resources/Pomodoro/pomodoro-complete.m4a" \
    "$app/Contents/Resources/zisla_ZislaKit.bundle/Contents/Resources/Pomodoro/pomodoro-complete.m4a" || {
      print -u2 -r -- "FAIL: build-app did not package the Pomodoro completion sound"
      exit 1
    }
done

for state in missing empty duplicate; do
  portrait_output="$TEMPORARY_ROOT/portrait-$state-output"
  mkdir -p "$portrait_output/zisla.app/Contents/Resources"
  print -r -- existing-app > "$portrait_output/zisla.app/Contents/Resources/marker"
  if output="$(
    PATH="$FAKE_BIN:$PATH" \
      FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
      FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
      FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
      FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
      FAKE_XCODE_APP="$XCODE_APP" \
      FAKE_PORTRAIT_LIBRARY_STATE="$state" \
      BUILD_ARCHITECTURES=arm64 \
      CODE_SIGN_IDENTITY=- \
      OUTPUT_DIRECTORY="$portrait_output" \
      SIGNING_MODE=adhoc \
      "$TEST_ROOT/Scripts/build-app.sh" 2>&1
  )"; then
    print -u2 -r -- "FAIL: build-app accepted a $state portrait Metal library"
    exit 1
  fi
  [[ "$output" == *"missing, empty, or ambiguous portrait Metal library"* && \
    "$(<"$portrait_output/zisla.app/Contents/Resources/marker")" == existing-app ]] || {
    print -u2 -r -- "FAIL: a $state portrait Metal library must fail before replacing an existing app"
    exit 1
  }
done
(
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    FAKE_PORTRAIT_LIBRARY_LAYOUT=flat \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY=- \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/portrait-flat-output" \
    SIGNING_MODE=adhoc \
    "$TEST_ROOT/Scripts/build-app.sh" >/dev/null
)
cmp -s \
  "$TEST_ROOT/.build/arm64/out/Products/Release/zisla_Zisla.bundle/RecordingPortraitKernels.metallib" \
  "$TEMPORARY_ROOT/portrait-flat-output/zisla.app/Contents/Resources/RecordingPortraitKernels.metallib" || {
    print -u2 -r -- "FAIL: build-app did not package the portrait library from a flat SwiftPM bundle"
    exit 1
  }
print -r -- "PASS: 4 portrait Metal library packaging cases"

function build_profile_fixture() {
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$TEMPORARY_ROOT/profile-build.txt" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    ZISLA_DEBUG_BUNDLE_ID="$1" \
    DEBUG_BUILD="$2" \
    CONFIGURATION="${3:-}" \
    FAKE_EXPECTED_CONFIGURATION="${3:-}" \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY=- \
    SIGNING_MODE=adhoc \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/profile-output" \
    "$TEST_ROOT/Scripts/build-app.sh"
}

for bundle in '' dev.wzz.zisla.debug dev.wzz.zisla.debug.fresh.profile-1; do
  build_profile_fixture "$bundle" true >/dev/null
  [[ "$(plutil -extract CFBundleIdentifier raw -o - "$TEMPORARY_ROOT/profile-output/zisla-debug.app/Contents/Info.plist")" == "${bundle:-dev.wzz.zisla.debug}" ]] || {
    print -u2 -r -- "FAIL: debug profile identity '$bundle' was not rendered"
    exit 1
  }
done
for configuration in debug release; do
  build_profile_fixture dev.wzz.zisla.debug true "$configuration" >/dev/null
done
for bundle in dev.wzz.zisla dev.wzz.zisla.debug.fresh. 'dev.wzz.zisla.debug.fresh.a/../../escape' \
    'dev.wzz.zisla.debug.fresh.a&b' 'dev.wzz.zisla.debug.fresh.1;touch marker'; do
  rm -f "$TEMPORARY_ROOT/profile-build.txt"
  previous_profile="$(<"$TEMPORARY_ROOT/profile-output/zisla-debug.app/Contents/Info.plist")"
  if output="$(build_profile_fixture "$bundle" true 2>&1)"; then
    print -u2 -r -- "FAIL: invalid debug profile identity '$bundle' was accepted"
    exit 1
  fi
  [[ "$output" == *"ZISLA_DEBUG_BUNDLE_ID must identify a regular or fresh debug build"* && \
    ! -e "$TEMPORARY_ROOT/profile-build.txt" && \
    "$(<"$TEMPORARY_ROOT/profile-output/zisla-debug.app/Contents/Info.plist")" == "$previous_profile" ]] || {
    print -u2 -r -- "FAIL: invalid profile identity must fail before building or changing the existing app"
    exit 1
  }
done
build_profile_fixture dev.wzz.zisla.debug.fresh.profile-1 false >/dev/null
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$TEMPORARY_ROOT/profile-output/zisla.app/Contents/Info.plist")" == dev.wzz.zisla && \
  "$(plutil -extract ZislaApplicationSupportDirectory raw -o - "$TEMPORARY_ROOT/profile-output/zisla.app/Contents/Info.plist")" == zisla ]] || {
  print -u2 -r -- "FAIL: fresh debug identity must not affect release builds or data paths"
  exit 1
}
print -r -- "PASS: 11 build-app fresh profile and configuration cases"

function expect_version() {
  local version="$1"
  local expected_version="$2"
  local channel="$3"
  local plist="$TEMPORARY_ROOT/version-output/zisla.app/Contents/Info.plist"

  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    VERSION="$version" \
    BUILD_NUMBER=42 \
    UPDATE_CHANNEL="$channel" \
    DEBUG_BUILD=false \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY=- \
    SIGNING_MODE=adhoc \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/version-output" \
    "$TEST_ROOT/Scripts/build-app.sh" >/dev/null

  [[ "$(plutil -extract CFBundleShortVersionString raw -o - "$plist")" == "$expected_version" && \
    "$(plutil -extract CFBundleVersion raw -o - "$plist")" == "42" && \
    "$(plutil -extract ZislaDefaultUpdateChannel raw -o - "$plist")" == "$channel" ]] || {
    print -u2 -r -- "FAIL: VERSION '$version' did not render the expected version, build number, and channel"
    exit 1
  }
}

function expect_version_failure() {
  local version="$1"
  local output
  local capture="$TEMPORARY_ROOT/invalid-version-build.txt"
  local output_directory="$TEMPORARY_ROOT/invalid-version-output"

  if output="$(
      PATH="$FAKE_BIN:$PATH" \
        FAKE_CAPTURE_FILE="$capture" \
      FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
      FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
      FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
      FAKE_XCODE_APP="$XCODE_APP" \
      VERSION="$version" \
      BUILD_ARCHITECTURES=arm64 \
      CODE_SIGN_IDENTITY=- \
      SIGNING_MODE=adhoc \
      OUTPUT_DIRECTORY="$output_directory" \
      "$TEST_ROOT/Scripts/build-app.sh" 2>&1
  )"; then
    print -u2 -r -- "FAIL: invalid VERSION '$version' was accepted"
    exit 1
  fi
  [[ "$output" == *"VERSION must be unknow or a semantic version"* && \
    ! -e "$capture" && ! -e "$output_directory" ]] || {
    print -u2 -r -- "FAIL: invalid VERSION '$version' did not fail before building or writing output"
    print -u2 -r -- "$output"
    exit 1
  }
}

expect_version "" unknow release
expect_version unknow unknow release
expect_version 1.2.3 1.2.3 release
expect_version 1.2.3-preview.1 1.2.3-preview.1 preview
expect_version_failure unknown
expect_version_failure v1.2.3
expect_version_failure "1.2.3/../../escape"

print -r -- "PASS: build-app identity, data, icon, and architecture isolation"
print -r -- "PASS: 8 build-app version cases"

touch "$FAKE_KEYCHAIN"
(
  PATH="$FAKE_BIN:$PATH" \
    FAKE_CAPTURE_FILE="$CAPTURE_FILE" \
    FAKE_CODESIGN_CAPTURE_FILE="$CODESIGN_CAPTURE_FILE" \
    FAKE_CODESIGN_STATE_FILE="$CODESIGN_STATE_FILE" \
    FAKE_CLT_DEVELOPER="$CLT_DEVELOPER" \
    FAKE_XCODE_APP="$XCODE_APP" \
    BUILD_ARCHITECTURES=arm64 \
    CODE_SIGN_IDENTITY='zisla Release Signing' \
    CODE_SIGN_KEYCHAIN="$FAKE_KEYCHAIN" \
    OUTPUT_DIRECTORY="$TEMPORARY_ROOT/certificate-output" \
    SIGNING_MODE=dev \
    "$TEST_ROOT/Scripts/build-app.sh" >/dev/null
)

[[ "$(<"$CODESIGN_CAPTURE_FILE")" == *"--sign zisla Release Signing"* ]] || {
  print -u2 -r -- "FAIL: build-app did not pass the stable certificate identity to codesign"
  exit 1
}
[[ "$(<"$CODESIGN_CAPTURE_FILE")" == *"--keychain $FAKE_KEYCHAIN"* ]] || {
  print -u2 -r -- "FAIL: build-app did not pass the release keychain to codesign"
  exit 1
}

CERTIFICATE_APP="$TEMPORARY_ROOT/certificate-output/zisla.app"
[[ ! -e "$CERTIFICATE_APP/Contents/Library/LaunchServices/dev.wzz.zisla.power-helper" ]] || {
  print -u2 -r -- "FAIL: keep-awake must not package a separate privileged helper"
  exit 1
}
if plutil -extract SMPrivilegedExecutables xml1 -o - "$CERTIFICATE_APP/Contents/Info.plist" >/dev/null 2>&1; then
  print -u2 -r -- "FAIL: keep-awake must not advertise helper installation"
  exit 1
fi

print -r -- "PASS: build-app identity, signing, data, icon, and architecture isolation"
