#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
SERVICE_LABEL="dev.wzz.zisla.debug"
USER_ID="$(id -u)"
SERVICE_DOMAIN="gui/$USER_ID"
SERVICE_TARGET="$SERVICE_DOMAIN/$SERVICE_LABEL"
SERVICE_LOCK="$HOME/Library/Caches/$SERVICE_LABEL.lock"
APP_DIRECTORY="$ROOT/dist"
APP="$APP_DIRECTORY/zisla-debug.app"
APP_BINARY="$APP/Contents/MacOS/zisla"
ADAPTER_SCRIPT="$APP/Contents/Resources/MediaRemoteAdapter/mediaremote-adapter.pl"
SOURCE_ADAPTER_SCRIPT="$ROOT/Resources/MediaRemoteAdapter/mediaremote-adapter.pl"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/$SERVICE_LABEL.plist"
OUT_LOG="$HOME/Library/Logs/zisla-debug.log"
ERROR_LOG="$HOME/Library/Logs/zisla-debug-error.log"

function fail() {
  print -u2 -r -- "错误：$1"
  exit 1
}

function matching_app_pids() {
  local pid
  local process_command

  for pid in ${(f)"$(pgrep -x zisla 2>/dev/null || true)"}; do
    process_command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    [[ "$process_command" == "$APP_BINARY"* ]] && print -r -- "$pid"
  done

  for pid in ${(f)"$(pgrep -x zisla-debug 2>/dev/null || true)"}; do
    process_command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    [[ "$process_command" == "$APP_BINARY"* ]] && print -r -- "$pid"
  done
}

function matching_pids() {
  local pid
  local process_command

  matching_app_pids

  for pid in ${(f)"$(pgrep -x perl 2>/dev/null || true)"}; do
    process_command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    if [[ "$process_command" == *"$ADAPTER_SCRIPT"* || "$process_command" == *"$SOURCE_ADAPTER_SCRIPT"* ]]; then
      print -r -- "$pid"
    fi
  done
}

function collect_matching_pids() {
  local -a pids

  pids=("${(@f)$(matching_pids)}")
  [[ ${#pids[@]} -eq 1 && -z "${pids[1]}" ]] && pids=()
  print -rl -- "${pids[@]}"
}

function service_is_loaded() {
  launchctl print "$SERVICE_TARGET" >/dev/null 2>&1
}

function wait_for_service_to_unload() {
  local attempt

  for ((attempt = 0; attempt < 50; attempt++)); do
    service_is_loaded || return 0
    sleep 0.1
  done

  return 1
}

function wait_for_processes_to_exit() {
  local attempt
  local -a pids

  for ((attempt = 0; attempt < 50; attempt++)); do
    pids=("${(@f)$(collect_matching_pids)}")
    [[ ${#pids[@]} -eq 1 && -z "${pids[1]}" ]] && pids=()
    (( ${#pids[@]} == 0 )) && return 0
    sleep 0.1
  done

  return 1
}

function wait_for_service_to_run() {
  local attempt
  local -a pids

  for ((attempt = 0; attempt < 50; attempt++)); do
    pids=("${(@f)$(collect_matching_pids)}")
    [[ ${#pids[@]} -eq 1 && -z "${pids[1]}" ]] && pids=()
    if service_is_loaded && (( ${#pids[@]} > 0 )); then
      print -r -- "${pids[1]}"
      return 0
    fi
    sleep 0.1
  done

  return 1
}

function stop_service() {
  local -a pids
  local -a app_pids

  if service_is_loaded; then
    launchctl bootout "$SERVICE_TARGET" || fail "无法卸载调试服务 $SERVICE_LABEL"
    wait_for_service_to_unload || fail "调试服务 $SERVICE_LABEL 仍在运行"
  fi

  app_pids=("${(@f)$(matching_app_pids)}")
  [[ ${#app_pids[@]} -eq 1 && -z "${app_pids[1]}" ]] && app_pids=()
  if (( ${#app_pids[@]} > 0 )); then
    osascript -e 'on run argv' -e 'tell application (item 1 of argv) to quit' -e 'end run' \
      "$APP" >/dev/null 2>&1 || true
  fi

  if ! wait_for_processes_to_exit; then
    pids=("${(@f)$(collect_matching_pids)}")
    [[ ${#pids[@]} -eq 1 && -z "${pids[1]}" ]] && pids=()
    (( ${#pids[@]} > 0 )) && kill -TERM "${pids[@]}"
    if ! wait_for_processes_to_exit; then
      pids=("${(@f)$(collect_matching_pids)}")
      [[ ${#pids[@]} -eq 1 && -z "${pids[1]}" ]] && pids=()
      (( ${#pids[@]} > 0 )) && kill -KILL "${pids[@]}"
      wait_for_processes_to_exit || fail "zisla 调试进程未能退出"
    fi
  fi

  rm -f "$LAUNCH_AGENT" "$OUT_LOG" "$ERROR_LOG"
  rm -rf "$APP"
  rmdir "$APP_DIRECTORY" 2>/dev/null || true
  print -r -- "zisla 调试服务已停止，运行时资源已清理。"
}

function resolve_dev_code_sign_identity() {
  local requested_identity="${CODE_SIGN_IDENTITY:-}"
  local discovered_identity

  if [[ -n "$requested_identity" ]]; then
    [[ "$requested_identity" != "-" ]] || fail \
      "调试服务不能使用 ad-hoc 签名；请设置 CODE_SIGN_IDENTITY 为稳定的开发证书"
    print -r -- "$requested_identity"
    return
  fi

  discovered_identity="$(
    security find-identity -v -p codesigning \
      | awk '/"Apple Development:/ && !identity { identity = $2 } END { print identity }'
  )"
  [[ -n "$discovered_identity" ]] || fail \
    "未找到 Apple Development 证书；请安装证书或显式设置 CODE_SIGN_IDENTITY"
  print -r -- "$discovered_identity"
}

function start_service() {
  local pid
  local dev_identity
  local first_launch=0
  local profile_directory=""
  local debug_bundle_identifier="$SERVICE_LABEL"
  local motion_preview="${ZISLA_DEBUG_MOTION:-}"

  [[ "${ZISLA_FIRST:-}" == "1" ]] && first_launch=1
  case "${CONFIGURATION:-debug}:$motion_preview" in
    debug:updates|debug:processing) ;;
    debug:onboarding) first_launch=1 ;;
    *) motion_preview="" ;;
  esac

  dev_identity="$(resolve_dev_code_sign_identity)"
  if [[ "${ZISLA_FRESH_START:-}" == "1" ]]; then
    profile_directory="$(mktemp -d "${SERVICE_LOCK:h}/zisla-debug-fresh.XXXXXX")"
    # A separate home alone still shares UserDefaults.standard through cfprefsd.
    debug_bundle_identifier="$SERVICE_LABEL.fresh.${profile_directory##*.}"
    first_launch=1
    print -r -- "首次默认值测试目录：$profile_directory"
  fi
  stop_service
  DEBUG_BUILD=true ZISLA_DEBUG_BUNDLE_ID="$debug_bundle_identifier" \
    OUTPUT_DIRECTORY="$APP_DIRECTORY" CODE_SIGN_IDENTITY="$dev_identity" SIGNING_MODE=dev \
    "$ROOT/Scripts/build-app.sh"
  [[ -x "$APP_BINARY" ]] || fail "构建未生成 zisla-debug.app 可执行文件"

  mkdir -p "${LAUNCH_AGENT:h}" "${OUT_LOG:h}"
  rm -f "$LAUNCH_AGENT"
  plutil -create xml1 "$LAUNCH_AGENT"
  plutil -insert Label -string "$SERVICE_LABEL" "$LAUNCH_AGENT"
  plutil -insert ProgramArguments -array "$LAUNCH_AGENT"
  plutil -insert ProgramArguments.0 -string "$APP_BINARY" "$LAUNCH_AGENT"
  plutil -insert EnvironmentVariables -dictionary "$LAUNCH_AGENT"
  plutil -insert EnvironmentVariables.ZISLA_FIRST -string "$first_launch" "$LAUNCH_AGENT"
  if [[ -n "$motion_preview" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_MOTION -string "$motion_preview" "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && -n "${ZISLA_DEBUG_ISLAND_SCENERY:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_ISLAND_SCENERY -string "$ZISLA_DEBUG_ISLAND_SCENERY" "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && -n "${ZISLA_DEBUG_SETTINGS_WEATHER:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_SETTINGS_WEATHER -string "$ZISLA_DEBUG_SETTINGS_WEATHER" "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_AI_ACCOUNT_BALANCE:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_AI_ACCOUNT_BALANCE -string "$ZISLA_DEBUG_AI_ACCOUNT_BALANCE" "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_AI_INLINE_APPROVAL:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_AI_INLINE_APPROVAL -string 1 "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_COLLAPSED_BUBBLES:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_COLLAPSED_BUBBLES -string "$ZISLA_DEBUG_COLLAPSED_BUBBLES" "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP -string 1 "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_DOWNLOAD_PROGRESS:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_DOWNLOAD_PROGRESS -string 1 "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_MODEL_UPDATE:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_MODEL_UPDATE -string 1 "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_THIRD_PARTY_PLUGINS:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_THIRD_PARTY_PLUGINS -string 1 "$LAUNCH_AGENT"
  fi
  if [[ "${CONFIGURATION:-debug}" == debug && "${ZISLA_DEBUG_GLIDE_CURSOR:-}" == 1 ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_GLIDE_CURSOR -string 1 "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_AI_MODEL_USAGE:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_AI_MODEL_USAGE -string "$ZISLA_DEBUG_AI_MODEL_USAGE" "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS -string "$ZISLA_DEBUG_RECOMMENDED_TOOL_ERRORS" "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_PET_ROTATION_SECONDS:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_PET_ROTATION_SECONDS -string "$ZISLA_DEBUG_PET_ROTATION_SECONDS" "$LAUNCH_AGENT"
  fi
  if [[ -n "${ZISLA_DEBUG_USER_CARE_SECONDS:-}" ]]; then
    plutil -insert EnvironmentVariables.ZISLA_DEBUG_USER_CARE_SECONDS -string "$ZISLA_DEBUG_USER_CARE_SECONDS" "$LAUNCH_AGENT"
  fi
  plutil -insert EnvironmentVariables.ZISLA_DEBUG_SHOW_CHARGE_TO_FULL -string "${ZISLA_DEBUG_SHOW_CHARGE_TO_FULL:-0}" "$LAUNCH_AGENT"
  plutil -insert EnvironmentVariables.ZISLA_DEBUG_IGNORE_KEYBOARD_STATS -string "${ZISLA_DEBUG_IGNORE_KEYBOARD_STATS:-0}" "$LAUNCH_AGENT"
  if [[ -n "$profile_directory" ]]; then
    plutil -insert EnvironmentVariables.CFFIXED_USER_HOME -string "$profile_directory" "$LAUNCH_AGENT"
  fi
  plutil -insert ProcessType -string Interactive "$LAUNCH_AGENT"
  plutil -insert RunAtLoad -bool true "$LAUNCH_AGENT"
  plutil -insert KeepAlive -dictionary "$LAUNCH_AGENT"
  plutil -insert KeepAlive.SuccessfulExit -bool false "$LAUNCH_AGENT"
  plutil -insert ThrottleInterval -integer 10 "$LAUNCH_AGENT"
  plutil -insert StandardOutPath -string "$OUT_LOG" "$LAUNCH_AGENT"
  plutil -insert StandardErrorPath -string "$ERROR_LOG" "$LAUNCH_AGENT"
  plutil -lint "$LAUNCH_AGENT" >/dev/null

  launchctl bootstrap "$SERVICE_DOMAIN" "$LAUNCH_AGENT"
  if ! pid="$(wait_for_service_to_run)"; then
    # Keep the crash log; stop_service would delete it and the built app.
    if ! launchctl bootout "$SERVICE_TARGET" && service_is_loaded; then
      fail "调试服务未能启动且无法卸载 $SERVICE_LABEL，请检查 $ERROR_LOG"
    fi
    fail "调试服务未能启动，请检查 $ERROR_LOG"
  fi
  print -r -- "zisla 调试服务已启动（PID $pid）。停止请执行：make stop"
}

function run_service_command() {
  case "${1:-}" in
    run|stop)
      zmodload zsh/system
      mkdir -p "${SERVICE_LOCK:h}"
      # Keep a stable inode while other worktrees are waiting for the service.
      touch "$SERVICE_LOCK"
      zsystem flock "$SERVICE_LOCK"
      if [[ "$1" == run ]]; then
        start_service
      else
        stop_service
      fi
      ;;
    *)
      print -u2 -r -- "用法：$0 {run|stop}"
      exit 64
      ;;
  esac
}

if [[ "${ZSH_EVAL_CONTEXT:-}" != *:file ]]; then
  run_service_command "$@"
fi
