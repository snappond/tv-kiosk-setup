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
  "ACTION_SELECT:remote.action.select"
  "ACTION_FOCUS_PREVIOUS:remote.action.focus_previous"
  "ACTION_FOCUS_NEXT:remote.action.focus_next"
  "ACTION_FULLSCREEN:remote.action.fullscreen"
  "ACTION_TOGGLE_OSK:remote.action.osk"
  "ACTION_BROWSER_BACK:remote.action.back"
  "ACTION_VOLUME_UP:remote.action.volume_up"
  "ACTION_VOLUME_DOWN:remote.action.volume_down"
  "ACTION_VOLUME_MUTE:remote.action.mute"
)
TMP_FILE=""

cleanup() {
  if [[ -n "$TMP_FILE" ]]; then
    rm -f -- "$TMP_FILE"
  fi
}
trap cleanup EXIT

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

tv_kiosk_print remote.key_inspection
mappings=()
finished=false
for item in "${ACTIONS[@]}"; do
  action="${item%%:*}"
  description_key="${item#*:}"
  while true; do
    description=$(tv_kiosk_message "$description_key")
    if ! read -r -p "$(tv_kiosk_message remote.keysym_prompt "$action" "$description")" keysym; then
      tv_kiosk_print remote.action_read_error "$action" >&2
      exit 1
    fi
    case "$keysym" in
      :q|:Q)
        finished=true
        break
        ;;
      "") break ;;
    esac

    if [[ "$keysym" == "NoSymbol" || ! "$keysym" =~ ^[[:alnum:]_+-]+$ ]]; then
      tv_kiosk_print remote.keysym_invalid "$keysym" >&2
      continue
    fi
    mappings+=("${action}=${keysym}")
    break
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
