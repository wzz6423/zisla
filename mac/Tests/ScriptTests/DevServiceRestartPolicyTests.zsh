#!/bin/zsh
set -euo pipefail

MAC_ROOT="${0:A:h:h:h}"
SOURCE_DEV_SERVICE="${1:-$MAC_ROOT/Scripts/dev-service.sh}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-dev-restart-policy.XXXXXX")"
trap 'find "$TEMPORARY_ROOT" -depth -delete' EXIT
export SOURCE_DEV_SERVICE TEMPORARY_ROOT

mkdir -p "$TEMPORARY_ROOT/mac/Scripts"
cat > "$TEMPORARY_ROOT/mac/Scripts/build-app.sh" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
mkdir -p "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS"
print -r -- '#!/bin/zsh' > "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS/zisla"
chmod +x "$OUTPUT_DIRECTORY/zisla-debug.app/Contents/MacOS/zisla"
SCRIPT
chmod +x "$TEMPORARY_ROOT/mac/Scripts/build-app.sh"

# Run production plist generation without accessing launchd or executing the app.
zsh -c '
set -euo pipefail
source "$SOURCE_DEV_SERVICE"
ROOT="$TEMPORARY_ROOT/mac"
APP_DIRECTORY="$TEMPORARY_ROOT/dist"
APP="$APP_DIRECTORY/zisla-debug.app"
APP_BINARY="$APP/Contents/MacOS/zisla"
SERVICE_LOCK="$TEMPORARY_ROOT/cache/service.lock"
LAUNCH_AGENT="$TEMPORARY_ROOT/LaunchAgents/service.plist"
OUT_LOG="$TEMPORARY_ROOT/logs/stdout.log"
ERROR_LOG="$TEMPORARY_ROOT/logs/stderr.log"
unset ZISLA_FRESH_START
function resolve_dev_code_sign_identity() { print -r -- TEST_IDENTITY }
function service_is_loaded() { return 1 }
function matching_app_pids() { return 0 }
function wait_for_processes_to_exit() { return 0 }
function wait_for_service_to_run() { print -r -- 4242 }
function launchctl() {
  [[ "$#" == 3 && "$1" == bootstrap && "$2" == "$SERVICE_DOMAIN" && "$3" == "$LAUNCH_AGENT" ]]
}
run_service_command run
' >/dev/null

python3 - "$TEMPORARY_ROOT/LaunchAgents/service.plist" "$TEMPORARY_ROOT/dist/zisla-debug.app/Contents/MacOS/zisla" <<'PYTHON'
import plistlib
import sys

with open(sys.argv[1], "rb") as source:
    agent = plistlib.load(source)
policy = agent["KeepAlive"]
if policy != {"SuccessfulExit": False} or type(policy) is not dict or type(policy["SuccessfulExit"]) is not bool:
    raise SystemExit(f"FAIL: quit exit code 0 must not restart; expected KeepAlive.SuccessfulExit=false, got {policy!r}")
assert agent["RunAtLoad"] is True, "An explicit make run must still start the app"
assert agent["ThrottleInterval"] == 10, "Abnormal restart throttling must remain ten seconds"
assert agent["ProgramArguments"] == [sys.argv[2]], "The monitored process must remain the managed app binary"
for outcome, successful, expected_restart in (
    ("quit-code-0", True, False),
    ("error-code-1", False, True),
    ("error-code-70", False, True),
    ("signal-termination", False, True),
):
    restart = successful == policy["SuccessfulExit"]
    assert restart == expected_restart, f"Unexpected restart contract for {outcome}"
    print(f"PASS: plist contract {outcome} restart={restart}")
print("PASS: explicit start, abnormal restart throttle, and app binary contract")
PYTHON
