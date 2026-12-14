#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROFILE_DIR="${SCRIPT_DIR}/../remotes"
source "${SCRIPT_DIR}/i18n.sh"
tv_kiosk_load_language
ACTIONS=(
  "ACTION_LAUNCHER_HOME:remote.action.home"
  "ACTION_TAB_NEXT:remote.action.tab_next"
  "ACTION_TAB_CLOSE:remote.action.tab_close"
  "ACTION_FULLSCREEN:remote.action.fullscreen"
  "ACTION_TOGGLE_OSK:remote.action.osk"
  "ACTION_BROWSER_BACK:remote.action.back"
  "ACTION_VOLUME_UP:remote.action.volume_up"
  "ACTION_VOLUME_DOWN:remote.action.volume_down"
  "ACTION_VOLUME_MUTE:remote.action.mute"
)
XEV_PID=""
CAPTURE_DIR=""
CAPTURE_FIFO=""
TMP_FILE=""
CAPTURED_KEYSYM=""

cleanup() {
  if [[ -n "$XEV_PID" ]]; then
    kill "$XEV_PID" 2>/dev/null || true
    wait "$XEV_PID" 2>/dev/null || true
  fi
  if [[ -n "$CAPTURE_DIR" ]]; then
    exec 3<&- || true
    rm -f -- "$CAPTURE_FIFO"
    rmdir "$CAPTURE_DIR" 2>/dev/null || true
  fi
  if [[ -n "$TMP_FILE" ]]; then
    rm -f -- "$TMP_FILE"
  fi
}
trap cleanup EXIT

start_capture() {
  if [[ -z "${DISPLAY:-}" ]]; then
    tv_kiosk_print remote.display_missing >&2
    return 1
  fi
  if ! command -v xev >/dev/null 2>&1 || ! command -v stdbuf >/dev/null 2>&1; then
    tv_kiosk_print remote.dependencies_missing >&2
    return 1
  fi

  CAPTURE_DIR=$(mktemp -d)
  CAPTURE_FIFO="${CAPTURE_DIR}/xev-output"
  mkfifo "$CAPTURE_FIFO"
  stdbuf -oL xev -name "Remote profile key capture" -event keyboard >"$CAPTURE_FIFO" &
  XEV_PID=$!
  exec 3<"$CAPTURE_FIFO"
}

capture_next_keysym() {
  local line
  local in_keypress=false

  while IFS= read -r line <&3; do
    if [[ "$line" == *"KeyPress event"* ]]; then
      in_keypress=true
      continue
    fi
    if [[ "$in_keypress" == true ]]; then
      if [[ "$line" =~ keysym[[:space:]]+0x[[:xdigit:]]+,[[:space:]]*([^,\)]*) ]]; then
        CAPTURED_KEYSYM=${BASH_REMATCH[1]}
        return 0
      fi
      if [[ "$line" == *" event"* ]]; then
        in_keypress=false
      fi
    fi
  done

  tv_kiosk_print remote.xev_exited >&2
  return 1
}

if [[ ! -d "$PROFILE_DIR" ]]; then
  tv_kiosk_print remote.directory_missing "$PROFILE_DIR" >&2
  exit 1
fi
PROFILE_DIR=$(cd "$PROFILE_DIR" && pwd)

if [[ -t 0 ]]; then
  tv_kiosk_select_language || exit 1
fi

if ! read -r -p "$(tv_kiosk_message remote.name_prompt): " profile_name; then
  tv_kiosk_print remote.name_read_error >&2
  exit 1
fi
if [[ ! "$profile_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]]; then
  tv_kiosk_print remote.name_invalid >&2
  exit 1
fi

profile_file="${PROFILE_DIR}/${profile_name}.conf"
if [[ -e "$profile_file" ]]; then
  if ! read -r -p "$(tv_kiosk_message remote.overwrite_prompt "$profile_file")" answer; then
    tv_kiosk_print remote.overwrite_read_error >&2
    exit 1
  fi
  if [[ ! "$answer" =~ ^[Yy]$ ]]; then
    tv_kiosk_print remote.cancelled
    exit 0
  fi
fi

tv_kiosk_print remote.instructions
tv_kiosk_print remote.focus_instructions

mappings=()
finished=false
for item in "${ACTIONS[@]}"; do
  action="${item%%:*}"
  description_key="${item#*:}"
  while true; do
    description=$(tv_kiosk_message "$description_key")
    if ! read -r -p "$(tv_kiosk_message remote.action_prompt "$action" "$description")" answer; then
      tv_kiosk_print remote.action_read_error "$action" >&2
      exit 1
    fi
    case "$answer" in
      "")
        if [[ -z "$XEV_PID" ]] && ! start_capture; then
          exit 1
        fi
        tv_kiosk_print remote.window_instructions
        if ! capture_next_keysym; then
          exit 1
        fi
        if [[ "$CAPTURED_KEYSYM" == "NoSymbol" ]] || [[ ! "$CAPTURED_KEYSYM" =~ ^[[:alnum:]_+-]+$ ]]; then
          tv_kiosk_print remote.invalid_keysym "$CAPTURED_KEYSYM" >&2
          continue
        fi
        mappings+=("${action}=${CAPTURED_KEYSYM}")
        tv_kiosk_print remote.captured "$CAPTURED_KEYSYM"
        break
        ;;
      s|S)
        break
        ;;
      q|Q)
        finished=true
        break
        ;;
      *)
        tv_kiosk_print remote.input_invalid >&2
        ;;
    esac
  done
  [[ "$finished" == true ]] && break
done

if [[ ${#mappings[@]} -eq 0 ]]; then
  tv_kiosk_print remote.no_keys >&2
  exit 1
fi

TMP_FILE=$(mktemp "${PROFILE_DIR}/.${profile_name}.XXXXXX")
printf '%s\n' "${mappings[@]}" >"$TMP_FILE"
mv -f -- "$TMP_FILE" "$profile_file"
TMP_FILE=""
tv_kiosk_print remote.created "$profile_file"
