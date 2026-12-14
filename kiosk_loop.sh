#!/usr/bin/env bash
set -uo pipefail

CONFIG_FILE="${HOME}/.config/tv-launcher/config.env"
LOG_DIR="${HOME}/.local/share/tv-launcher"
LOG_FILE="${LOG_DIR}/kiosk.log"
source "${HOME}/.local/bin/i18n.sh"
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
tv_kiosk_load_language "$CONFIG_FILE"
export CHROME_USER_DATA_DIR="${CHROME_USER_DATA_DIR:-$HOME/.config/google-chrome-tv}"
export XCURSOR_THEME=DMZ-White
export XCURSOR_SIZE=48

mkdir -p "$CHROME_USER_DATA_DIR/Default"
sed -i 's/"exit_type":"Crashed"/"exit_type":"Normal"/g' "$CHROME_USER_DATA_DIR/Default/Preferences" 2>/dev/null || true

wait_for_launcher() {
  until curl -fsS --max-time 3 "${LAUNCHER_URL%/}/healthz" >/dev/null 2>&1 || curl -fsS --max-time 3 "$LAUNCHER_URL" >/dev/null 2>&1; do
    tv_kiosk_print kiosk.waiting "$(date --iso-8601=seconds)" "$LAUNCHER_URL"
    sleep 3
  done
}

while true; do
  wait_for_launcher
  google-chrome-stable \
    --start-fullscreen \
    --disable-session-crashed-bubble \
    --disable-background-mode \
    --password-store=basic \
    --user-data-dir="$CHROME_USER_DATA_DIR" \
    "$LAUNCHER_URL" &
  chrome_pid=$!
  wait "$chrome_pid" 2>/dev/null || true
  tv_kiosk_print kiosk.chrome_exited "$(date --iso-8601=seconds)"
  sleep 3
done
