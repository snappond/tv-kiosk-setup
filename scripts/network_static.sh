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

if [[ "$NO_STATIC" != true ]] && ! python3 - "$ADDRESS" "$GATEWAY" "$DNS" <<'PY'
import ipaddress
import sys

try:
    interface = ipaddress.ip_interface(sys.argv[1])
    if interface.version != 4:
        raise ValueError("IPv4 address required")
    if sys.argv[2]:
        gateway = ipaddress.ip_address(sys.argv[2])
        if gateway.version != 4 or gateway not in interface.network:
            raise ValueError("gateway must be an IPv4 address in the configured subnet")
    if sys.argv[3]:
        for server in sys.argv[3].split(","):
            address = ipaddress.ip_address(server)
            if address.version != 4:
                raise ValueError("DNS server must be IPv4")
except ValueError:
    raise SystemExit(1)
PY
then
  tv_kiosk_print network.invalid_static_settings >&2
  exit 1
fi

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
    exit 1
  fi
fi

OLD_METHOD=$(nmcli -g ipv4.method connection show "$CONNECTION")
OLD_ADDRESSES=$(nmcli -g ipv4.addresses connection show "$CONNECTION" | paste -sd, -)
OLD_GATEWAY=$(nmcli -g ipv4.gateway connection show "$CONNECTION")
OLD_DNS=$(nmcli -g ipv4.dns connection show "$CONNECTION" | paste -sd, -)

restore_connection() {
  nmcli connection modify "$CONNECTION" \
    ipv4.method "$OLD_METHOD" \
    ipv4.addresses "$OLD_ADDRESSES" \
    ipv4.gateway "$OLD_GATEWAY" \
    ipv4.dns "$OLD_DNS" &&
    nmcli connection up "$CONNECTION"
}

if [[ "$NO_STATIC" == true ]]; then
  nmcli connection modify "$CONNECTION" ipv4.method auto ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
  nmcli connection up "$CONNECTION"
  tv_kiosk_print network.dhcp_restored
else
  [[ "$ADDRESS" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || { tv_kiosk_print network.invalid_cidr "$ADDRESS" >&2; exit 1; }
  if ! ip -4 -o addr show dev "$INTERFACE" | awk -v expected="${ADDRESS%%/*}" '{split($4, parts, "/"); if (parts[1] == expected) found=1} END{exit !found}' &&
    ! arping -D -q -c 2 -I "$INTERFACE" "${ADDRESS%%/*}"; then
    tv_kiosk_print network.address_conflict "$ADDRESS" >&2
    exit 1
  fi
  nmcli connection modify "$CONNECTION" ipv4.method manual ipv4.addresses "$ADDRESS" ipv4.gateway "$GATEWAY" ipv4.dns "$DNS"
  if ! nmcli connection up "$CONNECTION"; then
    tv_kiosk_print network.apply_failed >&2
    restore_connection || tv_kiosk_print network.rollback_failed >&2
    exit 1
  fi
  if ! ip -4 -o addr show dev "$INTERFACE" | awk -v expected="${ADDRESS%%/*}" '{split($4, parts, "/"); if (parts[1] == expected) found=1} END{exit !found}'; then
    tv_kiosk_print network.address_check_failed >&2
    restore_connection || tv_kiosk_print network.rollback_failed >&2
    exit 1
  fi
  tv_kiosk_print network.static_applied
fi

if [[ "$NO_STATIC" != true && -n "$GATEWAY" ]] && ! ping -c 1 -W 2 "$GATEWAY" >/dev/null 2>&1; then
  tv_kiosk_print network.gateway_unreachable >&2
  restore_connection || tv_kiosk_print network.rollback_failed >&2
  exit 1
fi
if [[ "$NO_STATIC" != true ]]; then tv_kiosk_print network.static_reservation_recommended; fi
