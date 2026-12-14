#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/i18n.sh"
language_was_set=${UI_LANGUAGE:-}
tv_kiosk_load_language

TYPE=auto
INTERFACE=""
CONNECTION=""
ADDRESS=""
GATEWAY=""
DNS=""
NO_STATIC=false
YES=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --network-type|--interface|--connection|--address|--gateway|--dns)
      if [[ $# -lt 2 || -z "$2" ]]; then
        tv_kiosk_print network.option_value_missing "$1" >&2
        exit 2
      fi
      ;;
  esac
  case "$1" in
    --network-type) TYPE=$2; shift 2 ;;
    --interface) INTERFACE=$2; shift 2 ;;
    --connection) CONNECTION=$2; shift 2 ;;
    --address) ADDRESS=$2; shift 2 ;;
    --gateway) GATEWAY=$2; shift 2 ;;
    --dns) DNS=$2; shift 2 ;;
    --no-static-ip) NO_STATIC=true; shift ;;
    --yes) YES=true; shift ;;
    *) tv_kiosk_print network.unknown_argument "$1" >&2; exit 2 ;;
  esac
done

if [[ "$YES" != true && -t 0 && -z "$language_was_set" && "$TV_KIOSK_LANGUAGE_SOURCE" == locale ]]; then
  tv_kiosk_select_language || exit 1
fi

if ! command -v nmcli >/dev/null 2>&1; then tv_kiosk_print network.nmcli_missing >&2; exit 1; fi
if [[ -z "$INTERFACE" ]]; then
  INTERFACE=$(ip -4 route show default 2>/dev/null | awk 'NR==1{print $5}')
fi
if [[ -z "$CONNECTION" && -n "$INTERFACE" ]]; then
  CONNECTION=$(nmcli -t -g GENERAL.CONNECTION device show "$INTERFACE" 2>/dev/null | sed 's/^:*$//')
fi
if [[ -z "$INTERFACE" || -z "$CONNECTION" ]]; then tv_kiosk_print network.connection_missing >&2; exit 1; fi

if [[ -z "$ADDRESS" ]]; then ADDRESS=$(nmcli -g IP4.ADDRESS device show "$INTERFACE" 2>/dev/null | head -1); fi
if [[ -z "$GATEWAY" ]]; then GATEWAY=$(nmcli -g IP4.GATEWAY device show "$INTERFACE" 2>/dev/null | head -1); fi
if [[ -z "$DNS" ]]; then DNS=$(nmcli -g IP4.DNS device show "$INTERFACE" 2>/dev/null | paste -sd, -); fi

if [[ "$YES" != true ]]; then
  tv_kiosk_print network.interface_label "$INTERFACE"
  tv_kiosk_print network.connection_label "$CONNECTION"
  tv_kiosk_print network.address_label "$ADDRESS"
  tv_kiosk_print network.gateway_label "$GATEWAY"
  tv_kiosk_print network.dns_label "$DNS"
  if ! read -r -p "$(tv_kiosk_message network.apply_prompt)" answer; then
    tv_kiosk_print network.confirm_read_error >&2
    exit 1
  fi
  if [[ "$answer" != "y" && "$answer" != "Y" ]]; then
    tv_kiosk_print network.cancelled
    exit 0
  fi
fi

backup="/tmp/${CONNECTION//[^A-Za-z0-z0-9]/_}.nmcli-backup"
nmcli connection show "$CONNECTION" >"$backup" || true

if [[ "$NO_STATIC" == true ]]; then
  nmcli connection modify "$CONNECTION" ipv4.method auto ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
  nmcli connection up "$CONNECTION"
  tv_kiosk_print network.dhcp_restored
else
  [[ "$ADDRESS" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || { tv_kiosk_print network.invalid_cidr "$ADDRESS" >&2; exit 1; }
  nmcli connection modify "$CONNECTION" ipv4.method manual ipv4.addresses "$ADDRESS" ipv4.gateway "$GATEWAY" ipv4.dns "$DNS"
  if ! nmcli connection up "$CONNECTION"; then
    tv_kiosk_print network.apply_failed >&2
    nmcli connection modify "$CONNECTION" ipv4.method auto ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
    nmcli connection up "$CONNECTION" || true
    exit 1
  fi
  tv_kiosk_print network.static_applied
fi

if [[ "$NO_STATIC" != true ]] && ! ip -4 addr show "$INTERFACE" | grep -q "${ADDRESS%%/*}"; then tv_kiosk_print network.address_check_failed >&2; fi
if [[ -n "$GATEWAY" ]] && ! ping -c 1 -W 2 "$GATEWAY" >/dev/null 2>&1; then tv_kiosk_print network.gateway_unreachable >&2; fi
