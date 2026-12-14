#!/usr/bin/env bash
set -euo pipefail

pidfile="${XDG_RUNTIME_DIR:-/tmp}/tv-launcher-onboard.pid"
if [[ -f "$pidfile" ]] && kill -0 "$(cat "$pidfile" 2>/dev/null)" 2>/dev/null; then
  kill "$(cat "$pidfile")" 2>/dev/null || true
  rm -f "$pidfile"
  exit 0
fi

if pgrep -x onboard >/dev/null 2>&1; then
  pkill -TERM -x onboard
  exit 0
fi

onboard --xid >/dev/null 2>&1 &
pid=$!
echo "$pid" >"$pidfile"
sleep 1
wmctrl -r Onboard -b add,above,sticky 2>/dev/null || true
