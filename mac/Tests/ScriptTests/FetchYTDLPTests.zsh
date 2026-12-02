#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-fetch-ytdlp-tests.XXXXXX")"
trap 'find "$TEMPORARY_ROOT" -depth -delete' EXIT

TEST_ROOT="$TEMPORARY_ROOT/project with spaces"
FAKE_BIN="$TEMPORARY_ROOT/bin"
DESTINATION="$TEST_ROOT/Tools/yt-dlp"
PROBE_LOG="$TEMPORARY_ROOT/probe.log"
mkdir -p "$TEST_ROOT/Scripts" "$TEST_ROOT/Tools" "$FAKE_BIN"
cp "$ROOT/Scripts/fetch-yt-dlp.sh" "$TEST_ROOT/Scripts/fetch-yt-dlp.sh"

cat > "$FAKE_BIN/gh" <<'SCRIPT'
#!/bin/zsh
set -euo pipefail
[[ "${FAKE_GH_FAILURE:-0}" == 0 ]] || exit 1
directory=""
while (( $# > 0 )); do
  if [[ "$1" == --dir ]]; then
    directory="$2"
    shift 2
  else
    shift
  fi
done
cat > "$directory/yt-dlp_macos" <<'BINARY'
#!/bin/sh
if [ "$1" = --version ]; then
  echo 2026.08.19
  exit 0
fi
printf '%s\n' "$*" > "$FAKE_YTDLP_PROBE_LOG"
case "${FAKE_YTDLP_MODE:-valid}" in
  valid)
    [ "$*" = '--ignore-config --no-plugin-dirs --impersonate= --list-impersonate-targets' ] || exit 64
    printf '[info] Available impersonate targets\nClient OS Source\nChrome-136 Macos-15 curl_cffi\n'
    ;;
  missing)
    case " $* " in
      *' --impersonate= '*)
        echo 'Impersonate target "" is not available. You may be missing dependencies required to support this target.' >&2
        exit 1
        ;;
    esac
    echo 'Chrome (not available) curl_cffi (not available)'
    ;;
  broken) exit 127 ;;
esac
BINARY
checksum="$(shasum -a 256 "$directory/yt-dlp_macos" | awk '{ print $1 }')"
[[ "${FAKE_BAD_CHECKSUM:-0}" == 0 ]] || checksum=invalid
print -r -- "$checksum  yt-dlp_macos" > "$directory/SHA2-256SUMS"
SCRIPT
chmod +x "$FAKE_BIN/gh"
export PATH="$FAKE_BIN:$PATH"
export FAKE_YTDLP_PROBE_LOG="$PROBE_LOG"

tests_run=0
for mode in missing broken; do
  (( tests_run += 1 ))
  print -r -- original > "$DESTINATION"
  if output="$(FAKE_YTDLP_MODE="$mode" "$TEST_ROOT/Scripts/fetch-yt-dlp.sh" "$DESTINATION" 2>&1)"; then
    print -u2 -r -- "FAIL: a $mode impersonation provider was installed"
    exit 1
  fi
  [[ "$(<"$DESTINATION")" == original ]] || { print -u2 'FAIL: failed validation replaced the existing helper'; exit 1; }
  [[ -z "$(find "$TEST_ROOT/Tools" -name '.yt-dlp.install.*' -print)" ]] || { print -u2 'FAIL: failed validation left a staged helper'; exit 1; }
done

for failure in FAKE_GH_FAILURE FAKE_BAD_CHECKSUM; do
  (( tests_run += 1 ))
  rm -f "$PROBE_LOG"
  if output="$(env "$failure=1" "$TEST_ROOT/Scripts/fetch-yt-dlp.sh" "$DESTINATION" 2>&1)"; then
    print -u2 -r -- "FAIL: $failure unexpectedly succeeded"
    exit 1
  fi
  [[ "$(<"$DESTINATION")" == original && ! -e "$PROBE_LOG" ]] || { print -u2 'FAIL: an unverified download was executed or installed'; exit 1; }
done

(( tests_run += 1 ))
if YTDLP_VERSION='../invalid' "$TEST_ROOT/Scripts/fetch-yt-dlp.sh" "$DESTINATION" >/dev/null 2>&1; then
  print -u2 'FAIL: an invalid version was accepted'
  exit 1
fi
[[ "$(<"$DESTINATION")" == original ]] || { print -u2 'FAIL: an invalid version changed the helper'; exit 1; }

for existing in yes no; do
  (( tests_run += 1 ))
  [[ "$existing" == yes ]] || rm "$DESTINATION"
  "$TEST_ROOT/Scripts/fetch-yt-dlp.sh" "$DESTINATION" >/dev/null
  [[ -x "$DESTINATION" ]] || { print -u2 'FAIL: the installed helper is not executable'; exit 1; }
  [[ "$(<"$PROBE_LOG")" == '--ignore-config --no-plugin-dirs --impersonate= --list-impersonate-targets' ]] || { print -u2 'FAIL: the helper was not validated offline'; exit 1; }
  [[ -z "$(find "$TEST_ROOT/Tools" -name '.yt-dlp.install.*' -print)" ]] || { print -u2 'FAIL: successful installation left a staged helper'; exit 1; }
done

print -r -- "PASS: $tests_run fetch-yt-dlp tests"
