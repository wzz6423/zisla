#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
PACKAGE_ROOT="$ROOT"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-control-cli-smoke.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

BUILD_ROOT="$TEST_ROOT/build"
SWIFT_FLAGS=(-Xswiftc -DSWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE)
swift build --package-path "$PACKAGE_ROOT" --scratch-path "$BUILD_ROOT" "${SWIFT_FLAGS[@]}" --product zislactl
BIN_PATH="$(swift build --package-path "$PACKAGE_ROOT" --scratch-path "$BUILD_ROOT" "${SWIFT_FLAGS[@]}" --show-bin-path)"
CLI="$BIN_PATH/zislactl"
[[ -x "$CLI" ]] || { print -u2 'zislactl was not built'; exit 1; }

TEST_HOME="$TEST_ROOT/home"
mkdir -p "$TEST_HOME"
export HOME="$TEST_HOME"
export CFFIXED_USER_HOME="$TEST_HOME"

DATABASE_PATH="$TEST_HOME/Library/Application Support/zisla/ai-state.sqlite"

run_success() {
  local expected="$1"
  shift
  if ! "$CLI" "$@" >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"; then
    print -u2 "Command failed: $*"
    cat "$TEST_ROOT/stderr" >&2
    exit 1
  fi
  [[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
  local actual="$(<"$TEST_ROOT/stdout")"
  [[ "$actual" == "$expected" ]] || {
    print -u2 "Unexpected output for: $*"
    print -u2 "Expected: $expected"
    print -u2 "Actual:   $actual"
    exit 1
  }
}

run_success '已更新任务 smoke-task（claude）CLI smoke task 35%' \
  update --id smoke-task --provider claude --title 'CLI smoke task' --progress 35 --detail 'first update'
[[ -f "$DATABASE_PATH" ]] || { print -u2 'Task update did not create the isolated database'; exit 1; }

run_success '[running] smoke-task claude CLI smoke task 35%' list
run_success '任务 smoke-task 已标记为完成' finish --id smoke-task
run_success '[succeeded] smoke-task claude CLI smoke task 100%' list

run_success '已更新状态卡片 smoke-card' \
  card-update --id smoke-card --title '部署状态 🚀' --value '阶段一/三' --status '进行中' --ttl 300 \
  --open-https https://example.com/

run_success '已推送实时活动 live-prod' \
  live-activity push --id live-prod --source ci --title 'Build' --value '40%' --progress 0.4 --tone info
"$CLI" live-activity list >"$TEST_ROOT/live-prod.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/live-prod.jsonl")" == *'"id":"live-prod"'* ]] || {
  print -u2 'live-activity list did not return live-prod'
  exit 1
}
run_success '已移除实时活动 live-prod' live-activity remove --id live-prod

DEBUG_DATABASE_PATH="$TEST_HOME/Library/Application Support/zisla-debug/ai-state.sqlite"
ZISLA_DEBUG=1 "$CLI" live-activity push --id live-debug --source ci --title 'Debug Build' --value '72%' --progress 0.72 --tone info --show-in-collapsed >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/stdout")" == '已推送实时活动 live-debug' ]] || {
  print -u2 'Unexpected debug live-activity push output'
  exit 1
}
[[ -f "$DEBUG_DATABASE_PATH" ]] || { print -u2 'ZISLA_DEBUG=1 did not create zisla-debug database'; exit 1; }
ZISLA_DEBUG=1 "$CLI" live-activity list >"$TEST_ROOT/live-debug.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/live-debug.jsonl")" == *'"id":"live-debug"'* ]] || {
  print -u2 'ZISLA_DEBUG=1 list did not return live-debug'
  exit 1
}
"$CLI" live-activity list >"$TEST_ROOT/live-prod-after-debug.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ ! -s "$TEST_ROOT/live-prod-after-debug.jsonl" ]] || {
  print -u2 'ZISLA_DEBUG=1 leaked live-debug into production zisla database'
  exit 1
}

BUNDLED_DEBUG_CLI="$TEST_ROOT/zisla-debug.app/Contents/Helpers/zislactl"
mkdir -p "${BUNDLED_DEBUG_CLI:h}"
cp "$CLI" "$BUNDLED_DEBUG_CLI"
chmod 0755 "$BUNDLED_DEBUG_CLI"
"$BUNDLED_DEBUG_CLI" live-activity push --id live-bundled-debug --source ci --title 'Bundled Debug' --value '80%' --progress 0.8 --tone info >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/stdout")" == '已推送实时活动 live-bundled-debug' ]] || {
  print -u2 'Unexpected bundled debug live-activity push output'
  exit 1
}
"$BUNDLED_DEBUG_CLI" live-activity list >"$TEST_ROOT/live-bundled-debug.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/live-bundled-debug.jsonl")" == *'"id":"live-bundled-debug"'* ]] || {
  print -u2 'Bundled zisla-debug.app zislactl did not target zisla-debug database'
  exit 1
}
"$CLI" live-activity list >"$TEST_ROOT/live-prod-after-bundled-debug.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ ! -s "$TEST_ROOT/live-prod-after-bundled-debug.jsonl" ]] || {
  print -u2 'Bundled zisla-debug.app zislactl leaked live-bundled-debug into production zisla database'
  exit 1
}

PATH_DEBUG_HOME="$TEST_ROOT/path-debug-home"
mkdir -p "$PATH_DEBUG_HOME"
HOME="$PATH_DEBUG_HOME" CFFIXED_USER_HOME="$PATH_DEBUG_HOME" \
  PATH="${BUNDLED_DEBUG_CLI:h}:$PATH" zislactl live-activity push --id live-bundled-debug-path --source ci --title 'Bundled Debug PATH' --value '85%' --progress 0.85 --tone info >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/stdout")" == '已推送实时活动 live-bundled-debug-path' ]] || {
  print -u2 'Unexpected bundled debug PATH live-activity push output'
  exit 1
}
[[ -f "$PATH_DEBUG_HOME/Library/Application Support/zisla-debug/ai-state.sqlite" ]] || {
  print -u2 'Bundled zisla-debug.app zislactl invoked via PATH did not create zisla-debug/ai-state.sqlite'
  exit 1
}
[[ ! -e "$PATH_DEBUG_HOME/Library/Application Support/zisla/ai-state.sqlite" ]] || {
  print -u2 'Bundled zisla-debug.app zislactl invoked via PATH wrote to zisla/ai-state.sqlite'
  exit 1
}

SYMLINK_DIR="$TEST_ROOT/symlink-bin"
SYMLINK_DEBUG_HOME="$TEST_ROOT/symlink-debug-home"
mkdir -p "$SYMLINK_DIR" "$SYMLINK_DEBUG_HOME"
ln -s "$BUNDLED_DEBUG_CLI" "$SYMLINK_DIR/zislactl"
HOME="$SYMLINK_DEBUG_HOME" CFFIXED_USER_HOME="$SYMLINK_DEBUG_HOME" \
  PATH="$SYMLINK_DIR:$PATH" zislactl live-activity push --id live-bundled-debug-symlink --source ci --title 'Bundled Debug Symlink' --value '90%' --progress 0.9 --tone info >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/stdout")" == '已推送实时活动 live-bundled-debug-symlink' ]] || {
  print -u2 'Unexpected bundled debug symlink live-activity push output'
  exit 1
}
[[ -f "$SYMLINK_DEBUG_HOME/Library/Application Support/zisla-debug/ai-state.sqlite" ]] || {
  print -u2 'Symlinked zisla-debug.app zislactl did not create zisla-debug/ai-state.sqlite'
  exit 1
}
[[ ! -e "$SYMLINK_DEBUG_HOME/Library/Application Support/zisla/ai-state.sqlite" ]] || {
  print -u2 'Symlinked zisla-debug.app zislactl wrote to zisla/ai-state.sqlite'
  exit 1
}

MIGRATION_HOME="$TEST_ROOT/migration-home"
ORBIT_DIR="$MIGRATION_HOME/Library/Application Support/Orbit"
MIGRATION_ZISLA_DIR="$MIGRATION_HOME/Library/Application Support/zisla"
mkdir -p "$ORBIT_DIR"
print 'legacy' >"$ORBIT_DIR/sentinel"
if HOME="$MIGRATION_HOME" CFFIXED_USER_HOME="$MIGRATION_HOME" "$CLI" bogus-command >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"; then
  print -u2 'Invalid command unexpectedly succeeded'
  exit 1
else
  STATUS=$?
fi
[[ "$STATUS" == 64 ]] || { print -u2 "Expected exit 64 for invalid command, got $STATUS"; exit 1; }
[[ ! -s "$TEST_ROOT/stdout" ]] || { print -u2 'Invalid command wrote to stdout'; exit 1; }
[[ -f "$ORBIT_DIR/sentinel" ]] || { print -u2 'Invalid command migrated Orbit directory'; exit 1; }
[[ ! -e "$MIGRATION_ZISLA_DIR" ]] || { print -u2 'Invalid command created zisla directory'; exit 1; }

HOME="$MIGRATION_HOME" CFFIXED_USER_HOME="$MIGRATION_HOME" "$CLI" help >"$TEST_ROOT/help.stdout" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
[[ "$(<"$TEST_ROOT/help.stdout")" == *'Library/Application Support/zisla/ai-state.sqlite'* ]] || {
  print -u2 'zislactl help did not report zisla/ai-state.sqlite'
  exit 1
}
[[ -f "$ORBIT_DIR/sentinel" ]] || { print -u2 'zislactl help migrated Orbit directory'; exit 1; }
[[ ! -e "$MIGRATION_ZISLA_DIR" ]] || { print -u2 'zislactl help created zisla directory'; exit 1; }

"$CLI" card-list >"$TEST_ROOT/cards.jsonl" 2>"$TEST_ROOT/stderr"
[[ ! -s "$TEST_ROOT/stderr" ]] || { cat "$TEST_ROOT/stderr" >&2; exit 1; }
python3 - "$TEST_ROOT/cards.jsonl" <<'PY'
import json
import sys
import time

with open(sys.argv[1], encoding="utf-8") as stream:
    cards = [json.loads(line) for line in stream if line.strip()]

assert len(cards) == 1, f"expected one card, found {len(cards)}"
card = cards[0]
assert card["id"] == "smoke-card"
assert card["title"] == "部署状态 🚀"
assert card["value"] == "阶段一/三"
assert card["status"] == "进行中"
assert 0 < card["expiresAt"] - time.time() <= 300
assert card["action"] == {"openHTTPS": {"_0": "https://example.com/"}}
PY

if "$CLI" finish --id missing-task >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"; then
  print -u2 'Missing-task finish unexpectedly succeeded'
  exit 1
else
  STATUS=$?
fi
[[ "$STATUS" == 65 ]] || { print -u2 "Expected exit 65, got $STATUS"; exit 1; }
[[ ! -s "$TEST_ROOT/stdout" ]] || { print -u2 'Failed finish wrote to stdout'; exit 1; }
[[ "$(<"$TEST_ROOT/stderr")" == '错误：未找到任务 missing-task' ]] || {
  print -u2 'Missing-task finish returned unexpected stderr'
  cat "$TEST_ROOT/stderr" >&2
  exit 1
}

if "$CLI" update --id invalid-task --title 'Invalid task' >"$TEST_ROOT/stdout" 2>"$TEST_ROOT/stderr"; then
  print -u2 'Invalid update unexpectedly succeeded'
  exit 1
else
  STATUS=$?
fi
[[ "$STATUS" == 64 ]] || { print -u2 "Expected exit 64, got $STATUS"; exit 1; }
[[ ! -s "$TEST_ROOT/stdout" ]] || { print -u2 'Invalid update wrote to stdout'; exit 1; }
[[ "$(<"$TEST_ROOT/stderr")" == '错误：缺少必填参数 --provider。' ]] || {
  print -u2 'Invalid update returned unexpected stderr'
  cat "$TEST_ROOT/stderr" >&2
  exit 1
}

print 'PASS: isolated zislactl task lifecycle, card JSON persistence, and CLI failures'
