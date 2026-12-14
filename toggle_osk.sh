#!/usr/bin/env bash
set -euo pipefail

source "$HOME/.local/bin/i18n.sh"
tv_kiosk_load_language "$HOME/.config/tv-launcher/config.env"

if ! command -v onboard >/dev/null 2>&1; then
  tv_kiosk_print osk.onboard_missing >&2
  exit 1
fi

pidfile="${XDG_RUNTIME_DIR:-/tmp}/tv-launcher-onboard.pid"
if [[ -f "$pidfile" ]] && kill -0 "$(cat "$pidfile" 2>/dev/null)" 2>/dev/null; then
  kill "$(cat "$pidfile")" 2>/dev/null || true
  rm -f "$pidfile"
  exit 0
fi

if pgrep -x onboard >/dev/null 2>&1; then
  if ! pkill -TERM -x onboard; then
    tv_kiosk_print osk.stop_failed >&2
    exit 1
  fi
  exit 0
fi

onboard --xid >/dev/null 2>&1 &
pid=$!
if ! echo "$pid" >"$pidfile"; then
  tv_kiosk_print osk.pidfile_write_failed "$pidfile" >&2
  kill "$pid" 2>/dev/null || true
  exit 1
fi
sleep 1
wmctrl -r Onboard -b add,above,sticky 2>/dev/null || true
