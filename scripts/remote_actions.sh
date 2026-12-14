#!/usr/bin/env bash
set -euo pipefail

action=$1
case "$action" in
  ACTION_LAUNCHER_HOME) xdotool key --clearmodifiers ctrl+1 ;;
  ACTION_TAB_NEXT) xdotool key --clearmodifiers ctrl+Tab ;;
  ACTION_TAB_CLOSE) xdotool key --clearmodifiers ctrl+w ;;
  ACTION_FULLSCREEN) xdotool key --clearmodifiers F11 ;;
  ACTION_TOGGLE_OSK) "$HOME/.local/bin/toggle_osk.sh" ;;
  ACTION_BROWSER_BACK) xdotool key --clearmodifiers alt+Left ;;
  ACTION_VOLUME_UP) pactl set-sink-volume @DEFAULT_SINK@ +5% ;;
  ACTION_VOLUME_DOWN) pactl set-sink-volume @DEFAULT_SINK@ -5% ;;
  ACTION_VOLUME_MUTE) pactl set-sink-mute @DEFAULT_SINK@ toggle ;;
  *) echo "未知のリモコンアクション: $action" >&2; exit 1 ;;
esac
