#!/usr/bin/env bash
set -uo pipefail

CONFIG_FILE="${HOME}/.config/tv-launcher/config.env"
LOG_DIR="${HOME}/.local/share/tv-launcher"
LOG_FILE="${LOG_DIR}/kiosk.log"
mkdir -p "$LOG_DIR"
if ! exec >>"$LOG_FILE" 2>&1; then
  echo "Unable to write kiosk log: $LOG_FILE" >&2
  exit 1
fi

source "$CONFIG_FILE"
export CHROME_USER_DATA_DIR="${CHROME_USER_DATA_DIR:-$HOME/.config/google-chrome-tv}"

mkdir -p "$CHROME_USER_DATA_DIR/Default"
sed -i 's/"exit_type":"Crashed"/"exit_type":"Normal"/g' "$CHROME_USER_DATA_DIR/Default/Preferences" 2>/dev/null || true

wait_for_launcher() {
  until curl -fsS --max-time 3 "${LAUNCHER_URL%/}/healthz" >/dev/null 2>&1 || curl -fsS --max-time 3 "$LAUNCHER_URL" >/dev/null 2>&1; do
    echo "$(date --iso-8601=seconds) waiting for $LAUNCHER_URL"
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
  echo "$(date --iso-8601=seconds) Chrome exited; restarting"
  sleep 3
done
