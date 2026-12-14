#!/usr/bin/env bash
set -euo pipefail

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
    --network-type) TYPE=$2; shift 2 ;;
    --interface) INTERFACE=$2; shift 2 ;;
    --connection) CONNECTION=$2; shift 2 ;;
    --address) ADDRESS=$2; shift 2 ;;
    --gateway) GATEWAY=$2; shift 2 ;;
    --dns) DNS=$2; shift 2 ;;
    --no-static-ip) NO_STATIC=true; shift ;;
    --yes) YES=true; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if ! command -v nmcli >/dev/null 2>&1; then echo "NetworkManager (nmcli) is unavailable"; exit 1; fi
if [[ -z "$INTERFACE" ]]; then
  INTERFACE=$(ip -4 route show default 2>/dev/null | awk 'NR==1{print $5}')
fi
if [[ -z "$CONNECTION" && -n "$INTERFACE" ]]; then
  CONNECTION=$(nmcli -t -g GENERAL.CONNECTION device show "$INTERFACE" 2>/dev/null | sed 's/^:*$//')
fi
if [[ -z "$INTERFACE" || -z "$CONNECTION" ]]; then echo "アクティブなネット接続または接続名を検出できません"; exit 1; fi

if [[ -z "$ADDRESS" ]]; then ADDRESS=$(nmcli -g IP4.ADDRESS device show "$INTERFACE" 2>/dev/null | head -1); fi
if [[ -z "$GATEWAY" ]]; then GATEWAY=$(nmcli -g IP4.GATEWAY device show "$INTERFACE" 2>/dev/null | head -1); fi
if [[ -z "$DNS" ]]; then DNS=$(nmcli -g IP4.DNS device show "$INTERFACE" 2>/dev/null | paste -sd, -); fi

if [[ "$YES" != true ]]; then
  echo "Interface: $INTERFACE"
  echo "Connection: $CONNECTION"
  echo "Address: $ADDRESS"
  echo "Gateway: $GATEWAY"
  echo "DNS: $DNS"
  read -r -p "この設定を適用しますか? [y/N] " answer
  [[ "$answer" == "y" || "$answer" == "Y" ]] || exit 0
fi

backup="/tmp/${CONNECTION//[^A-Za-z0-z0-9]/_}.nmcli-backup"
nmcli connection show "$CONNECTION" >"$backup" || true

if [[ "$NO_STATIC" == true ]]; then
  nmcli connection modify "$CONNECTION" ipv4.method auto ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
  nmcli connection up "$CONNECTION"
  echo "DHCPへ戻しました"
else
  [[ "$ADDRESS" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$ ]] || { echo "不正なCIDRです: $ADDRESS"; exit 1; }
  nmcli connection modify "$CONNECTION" ipv4.method manual ipv4.addresses "$ADDRESS" ipv4.gateway "$GATEWAY" ipv4.dns "$DNS"
  if ! nmcli connection up "$CONNECTION"; then
    echo "固定IPの適用に失敗しました。プロファイルを復元します"
    nmcli connection modify "$CONNECTION" ipv4.method auto ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
    nmcli connection up "$CONNECTION" || true
    exit 1
  fi
fi

if ! ip -4 addr show "$INTERFACE" | grep -q "${ADDRESS%%/*}"; then echo "アドレスの適用を確認できません"; fi
if [[ -n "$GATEWAY" ]] && ! ping -c 1 -W 2 "$GATEWAY" >/dev/null 2>&1; then echo "警告: ゲートウェイへ到達できません"; fi
