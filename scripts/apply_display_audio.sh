#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONFIG_FILE="${HOME}/.config/tv-launcher/config.env"
LOG_DIR="${HOME}/.local/share/tv-launcher"
LOG_FILE="${LOG_DIR}/kiosk.log"

source "${SCRIPT_DIR}/i18n.sh"
tv_kiosk_load_language "$CONFIG_FILE"
mkdir -p "$LOG_DIR"
if ! exec >>"$LOG_FILE" 2>&1; then
  tv_kiosk_print kiosk.log_write_failed "$LOG_FILE" >&2
  exit 1
fi

if [[ ! -r "$CONFIG_FILE" ]]; then
  tv_kiosk_print kiosk.config_missing "$CONFIG_FILE" >&2
  exit 1
fi
source "$CONFIG_FILE"

if ! command -v xrandr >/dev/null 2>&1; then
  tv_kiosk_print display_audio.xrandr_missing >&2
else
  primary_output=${PRIMARY_OUTPUT:-$(xrandr --query 2>/dev/null | awk '/ connected primary/ {print $1; found=1; exit} / connected/ && !first {first=$1} END {if (!found && first) print first}')}
  if [[ -n "$primary_output" ]] && ! xrandr --output "$primary_output" --primary --auto; then
    tv_kiosk_print display_audio.primary_failed "$primary_output" >&2
  fi
  if [[ "${DISABLE_INTERNAL_DISPLAY:-false}" == "true" ]]; then
    if [[ -z "${INTERNAL_OUTPUT:-}" ]]; then
      tv_kiosk_print display_audio.internal_missing >&2
    elif ! xrandr --output "$INTERNAL_OUTPUT" --off; then
      tv_kiosk_print display_audio.internal_failed "$INTERNAL_OUTPUT" >&2
    fi
  fi
fi

if [[ -n "${AUDIO_SINK:-}" ]]; then
  if ! command -v pactl >/dev/null 2>&1; then
    tv_kiosk_print display_audio.pactl_missing >&2
  elif ! pactl set-default-sink "$AUDIO_SINK"; then
    tv_kiosk_print display_audio.sink_failed "$AUDIO_SINK" >&2
  fi
fi
