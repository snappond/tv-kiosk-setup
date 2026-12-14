#!/usr/bin/env bash
set -euo pipefail

source "$HOME/.local/bin/i18n.sh"
tv_kiosk_load_language "$HOME/.config/tv-launcher/config.env"

if [[ $# -ne 1 ]]; then
  tv_kiosk_print remote_action.usage >&2
  exit 2
fi

action=$1
run_remote_command() {
  if ! "$@"; then
    tv_kiosk_print remote_action.failed "$action" >&2
    return 1
  fi
}

case "$action" in
  ACTION_LAUNCHER_HOME) run_remote_command xdotool key --clearmodifiers ctrl+1 ;;
  ACTION_TAB_NEXT) run_remote_command xdotool key --clearmodifiers ctrl+Tab ;;
  ACTION_TAB_CLOSE)
    run_remote_command xdotool keyup Alt_L
    run_remote_command xdotool key --clearmodifiers ctrl+w
    ;;
  ACTION_SELECT) run_remote_command xdotool key --clearmodifiers Return ;;
  ACTION_FOCUS_PREVIOUS) run_remote_command xdotool key --clearmodifiers ctrl+Up ;;
  ACTION_FOCUS_NEXT) run_remote_command xdotool key --clearmodifiers ctrl+Down ;;
  ACTION_FULLSCREEN) run_remote_command xdotool key --clearmodifiers F11 ;;
  ACTION_TOGGLE_OSK) "$HOME/.local/bin/toggle_osk.sh" ;;
  ACTION_BROWSER_BACK) run_remote_command xdotool key --clearmodifiers alt+Left ;;
  ACTION_VOLUME_UP) run_remote_command pactl set-sink-volume @DEFAULT_SINK@ +5% ;;
  ACTION_VOLUME_DOWN) run_remote_command pactl set-sink-volume @DEFAULT_SINK@ -5% ;;
  ACTION_VOLUME_MUTE) run_remote_command pactl set-sink-mute @DEFAULT_SINK@ toggle ;;
  *) tv_kiosk_print remote_action.unknown "$action" >&2; exit 1 ;;
esac
