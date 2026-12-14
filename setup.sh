#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ORIGINAL_ARGS=("$@")
SETUP_RELEASE_TAG="v0.0.9"
REQUIRED_SETUP_FILES=(
  "compose.yml"
  "kiosk_loop.sh"
  "toggle_osk.sh"
  "scripts/network_static.sh"
  "scripts/remote_actions.sh"
  "remotes/default.conf"
)
LAUNCHER_MODE=""
LAUNCHER_URL=""
LAUNCHER_IMAGE=""
PRIMARY_OUTPUT=""
DISABLE_INTERNAL_DISPLAY=""
INTERNAL_OUTPUT=""
AUDIO_SINK=""
INHIBIT_LID_SUSPEND=""
REMOTE_PROFILE=""
NETWORK_TYPE=""
NETWORK_INTERFACE=""
NETWORK_CONNECTION=""
NETWORK_ADDRESS_CIDR=""
NETWORK_GATEWAY=""
NETWORK_DNS=""
NO_STATIC_IP=false
YES=false

usage() {
  cat <<'EOF'
Usage: sudo ./setup.sh [options]
  --launcher-mode local|remote
  --launcher-url URL
  --launcher-image IMAGE
  --primary-output OUTPUT
  --disable-internal-display true|false
  --internal-output OUTPUT
  --audio-sink SINK
  --lid-inhibit true|false
  --remote-profile NAME
  --network-type wifi|ethernet|auto
  --interface NAME
  --connection NAME
  --address CIDR
  --gateway ADDRESS
  --dns LIST
  --no-static-ip
  --yes
EOF
}

setup_files_present() {
  local root=$1
  local file
  for file in "${REQUIRED_SETUP_FILES[@]}"; do
    [[ -f "${root}/${file}" ]] || return 1
  done
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --launcher-mode) LAUNCHER_MODE=$2; shift 2 ;;
    --launcher-url) LAUNCHER_URL=$2; shift 2 ;;
    --launcher-image) LAUNCHER_IMAGE=$2; shift 2 ;;
    --primary-output) PRIMARY_OUTPUT=$2; shift 2 ;;
    --disable-internal-display) DISABLE_INTERNAL_DISPLAY=$2; shift 2 ;;
    --internal-output) INTERNAL_OUTPUT=$2; shift 2 ;;
    --audio-sink) AUDIO_SINK=$2; shift 2 ;;
    --lid-inhibit) INHIBIT_LID_SUSPEND=$2; shift 2 ;;
    --remote-profile) REMOTE_PROFILE=$2; shift 2 ;;
    --network-type) NETWORK_TYPE=$2; shift 2 ;;
    --interface) NETWORK_INTERFACE=$2; shift 2 ;;
    --connection) NETWORK_CONNECTION=$2; shift 2 ;;
    --address) NETWORK_ADDRESS_CIDR=$2; shift 2 ;;
    --gateway) NETWORK_GATEWAY=$2; shift 2 ;;
    --dns) NETWORK_DNS=$2; shift 2 ;;
    --no-static-ip) NO_STATIC_IP=true; shift ;;
    --yes) YES=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

load_existing() {
  [[ -f "$CONFIG_FILE" ]] || return 0
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
}

message() {
  local key=$1
  if [[ "$WIZARD_LANGUAGE" == "en" ]]; then
    case "$key" in
      header) printf '%s' "Configure the kiosk. Existing display, audio, and network settings will be kept." ;;
      mode_prompt) printf '%s' "Launcher mode (local/remote)" ;;
      mode_invalid) printf '%s' "Enter local or remote." ;;
      url_prompt) printf '%s' "Launcher URL" ;;
      url_invalid) printf '%s' "Enter a URL starting with http:// or https://." ;;
      image_prompt) printf '%s' "Launcher Docker image" ;;
      image_invalid) printf '%s' "Enter a Docker image name without spaces." ;;
      profile_list) printf '%s' "Available remote profiles" ;;
      profile_prompt) printf '%s' "Remote profile" ;;
      profile_invalid) printf '%s' "Enter a profile name from the list." ;;
      no_profiles) printf '%s' "No remote profiles are available." ;;
      summary) printf '%s' "Configuration summary:" ;;
      mode_label) printf '%s' "Launcher mode" ;;
      url_label) printf '%s' "Launcher URL" ;;
      image_label) printf '%s' "Docker image" ;;
      profile_label) printf '%s' "Remote profile" ;;
      confirm_prompt) printf '%s' "Continue with these settings? [Y/n]: " ;;
      confirm_error) printf '%s' "Could not read confirmation." ;;
      confirm_invalid) printf '%s' "Enter y or n." ;;
      cancel) printf '%s' "Setup cancelled." ;;
      read_error) printf '%s' "Could not read input" ;;
      *) printf '%s' "$key" ;;
    esac
  else
    case "$key" in
      header) printf '%s' "キオスクの設定を入力してください。表示・音声・ネットワーク等は現在の設定を維持します。" ;;
      mode_prompt) printf '%s' "起動方式 (local/remote)" ;;
      mode_invalid) printf '%s' "local または remote を入力してください" ;;
      url_prompt) printf '%s' "ランチャーの接続URL" ;;
      url_invalid) printf '%s' "http:// または https:// から始まるURLを入力してください" ;;
      image_prompt) printf '%s' "ランチャーのDockerイメージ" ;;
      image_invalid) printf '%s' "空白を含まないDockerイメージ名を入力してください" ;;
      profile_list) printf '%s' "利用可能なリモコンプロファイル" ;;
      profile_prompt) printf '%s' "リモコンプロファイル" ;;
      profile_invalid) printf '%s' "一覧にあるプロファイル名を入力してください" ;;
      no_profiles) printf '%s' "利用可能なリモコンプロファイルがありません" ;;
      summary) printf '%s' "設定内容:" ;;
      mode_label) printf '%s' "起動方式" ;;
      url_label) printf '%s' "接続URL" ;;
      image_label) printf '%s' "Dockerイメージ" ;;
      profile_label) printf '%s' "リモコンプロファイル" ;;
      confirm_prompt) printf '%s' "この設定でセットアップを続行しますか? [Y/n]: " ;;
      confirm_error) printf '%s' "確認入力を読み取れません" ;;
      confirm_invalid) printf '%s' "y または n を入力してください" ;;
      cancel) printf '%s' "セットアップをキャンセルしました" ;;
      read_error) printf '%s' "入力を読み取れません" ;;
      *) printf '%s' "$key" ;;
    esac
  fi
}

ask_value() {
  local label=$1
  local default=$2
  local value
  if ! read -r -p "${label} [${default}]: " value; then
    printf '%s: %s\n' "$(message read_error)" "$label" >&2
    return 1
  fi
  REPLY=${value:-$default}
}

configure_interactively() {
  local configured_mode=$LAUNCHER_MODE
  local url_default
  local image_default
  local profile_file
  local profile_name
  local profile_valid
  local confirm
  local language_choice
  local language_default
  local language_default_number
  local locale
  local available_profiles=()

  locale=${LC_ALL:-${LC_MESSAGES:-${LANG:-C}}}
  language_default=en
  language_default_number=2
  if [[ "$locale" == ja* ]]; then
    language_default=ja
    language_default_number=1
  fi
  while true; do
    if ! read -r -p "表示言語 / Language [1=日本語, 2=English] (default ${language_default_number}): " language_choice; then
      echo "言語選択を読み取れません / Could not read language selection." >&2
      return 1
    fi
    case "${language_choice:-$language_default_number}" in
      1|ja|Japanese|日本語) WIZARD_LANGUAGE=ja; break ;;
      2|en|English) WIZARD_LANGUAGE=en; break ;;
      *) echo "1 (日本語) または 2 (English) を入力してください / Enter 1 (Japanese) or 2 (English)." >&2 ;;
    esac
  done

  echo "$(message header)"

  while true; do
    ask_value "$(message mode_prompt)" "$LAUNCHER_MODE" || return 1
    case "$REPLY" in
      local|remote) LAUNCHER_MODE=$REPLY; break ;;
      *) echo "$(message mode_invalid)" >&2 ;;
    esac
  done

  if [[ "$LAUNCHER_MODE" != "$configured_mode" && -z "$ARG_LAUNCHER_URL" ]]; then
    LAUNCHER_URL=""
  fi
  url_default=$LAUNCHER_URL
  if [[ -z "$url_default" ]]; then
    if [[ "$LAUNCHER_MODE" == "local" ]]; then
      url_default="http://localhost:8080"
    else
      url_default="http://${NETWORK_CONNECTION:-launcher}:8080"
    fi
  fi
  while true; do
    ask_value "$(message url_prompt)" "$url_default" || return 1
    if [[ "$REPLY" =~ ^https?://[^[:space:]]+$ ]]; then
      LAUNCHER_URL=$REPLY
      break
    fi
    echo "$(message url_invalid)" >&2
  done

  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    image_default=$LAUNCHER_IMAGE
    while true; do
      ask_value "$(message image_prompt)" "$image_default" || return 1
      if [[ -n "$REPLY" && ! "$REPLY" =~ [[:space:]] ]]; then
        LAUNCHER_IMAGE=$REPLY
        break
      fi
      echo "$(message image_invalid)" >&2
    done
  fi

  for profile_file in "${SCRIPT_DIR}"/remotes/*.conf; do
    [[ -f "$profile_file" ]] || continue
    profile_name=${profile_file##*/}
    available_profiles+=("${profile_name%.conf}")
  done
  if [[ ${#available_profiles[@]} -eq 0 ]]; then
    echo "$(message no_profiles)" >&2
    return 1
  fi
  printf '%s: %s\n' "$(message profile_list)" "${available_profiles[*]}"
  while true; do
    ask_value "$(message profile_prompt)" "$REMOTE_PROFILE" || return 1
    profile_valid=false
    for profile_name in "${available_profiles[@]}"; do
      if [[ "$REPLY" == "$profile_name" ]]; then
        profile_valid=true
        break
      fi
    done
    if [[ "$profile_valid" == true ]]; then
      REMOTE_PROFILE=$REPLY
      break
    fi
    echo "$(message profile_invalid)" >&2
  done

  echo
  echo "$(message summary)"
  echo "  $(message mode_label): $LAUNCHER_MODE"
  echo "  $(message url_label): $LAUNCHER_URL"
  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    echo "  $(message image_label): $LAUNCHER_IMAGE"
  fi
  echo "  $(message profile_label): $REMOTE_PROFILE"
  while true; do
    if ! read -r -p "$(message confirm_prompt)" confirm; then
      echo "$(message confirm_error)" >&2
      return 1
    fi
    case "$confirm" in
      ""|y|Y) break ;;
      n|N) echo "$(message cancel)"; exit 0 ;;
      *) echo "$(message confirm_invalid)" >&2 ;;
    esac
  done
}

if [[ "$(uname -m)" != "x86_64" ]]; then echo "このセットアップはx86_64専用です" >&2; exit 1; fi
if [[ ! -r /etc/os-release ]]; then echo "OS情報を読み込めません" >&2; exit 1; fi
source /etc/os-release
ubuntu_major="${VERSION_ID:-}"
ubuntu_major="${ubuntu_major%%.*}"
if [[ "${ID:-}" != "ubuntu" ]] || [[ ! "$ubuntu_major" =~ ^[0-9]+$ ]] || (( 10#$ubuntu_major < 24 )); then
  echo "警告: Ubuntu 24未満またはUbuntu以外の環境です (${PRETTY_NAME:-unknown})" >&2
fi

if [[ $EUID -ne 0 ]]; then echo "セットアップにはsudoで実行してください"; exit 1; fi

if ! setup_files_present "$SCRIPT_DIR"; then
  echo "セットアップに必要なファイルが見つからないため、GitHubから取得します。"
  bootstrap_dir="/opt/tv-kiosk-setup/${SETUP_RELEASE_TAG}"
  if ! setup_files_present "$bootstrap_dir"; then
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1 && ! command -v python3 >/dev/null 2>&1; then
      echo "ダウンロードに必要なcurl、wget、またはpython3がありません" >&2
      exit 1
    fi
    bootstrap_tmp=$(mktemp -d)
    trap 'rm -rf -- "$bootstrap_tmp"' EXIT
    archive="${bootstrap_tmp}/tv-kiosk-setup.tar.gz"
    archive_url="https://github.com/snappond/tv-kiosk-setup/archive/refs/tags/${SETUP_RELEASE_TAG}.tar.gz"
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL --retry 3 "$archive_url" -o "$archive"
    elif command -v wget >/dev/null 2>&1; then
      wget -qO "$archive" "$archive_url"
    else
      python3 - "$archive_url" "$archive" <<'PY'
import shutil
import sys
from urllib.request import urlopen

with urlopen(sys.argv[1]) as response, open(sys.argv[2], "wb") as archive_file:
    shutil.copyfileobj(response, archive_file)
PY
    fi
    tar -xzf "$archive" -C "$bootstrap_tmp"
    source_dir=$(find "$bootstrap_tmp" -mindepth 1 -maxdepth 1 -type d -print -quit || true)
    if [[ -z "$source_dir" ]] || ! setup_files_present "$source_dir"; then
      echo "ダウンロードしたセットアップファイルの構成が不正です" >&2
      exit 1
    fi
    install -d -m 0755 "$bootstrap_dir"
    cp -a "${source_dir}/." "${bootstrap_dir}/"
  fi
  if ! setup_files_present "$bootstrap_dir"; then
    echo "セットアップファイルの展開に失敗しました: $bootstrap_dir" >&2
    exit 1
  fi
  echo "取得したセットアップ一式から再実行します: $bootstrap_dir"
  bash "${bootstrap_dir}/setup.sh" "${ORIGINAL_ARGS[@]}"
  exit $?
fi

TARGET_USER="${SUDO_USER:-${USER:-}}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then echo "対象ユーザーを特定できません"; exit 1; fi
TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
CONFIG_DIR="${TARGET_HOME}/.config/tv-launcher"
CONFIG_FILE="${CONFIG_DIR}/config.env"
LOG_DIR="${TARGET_HOME}/.local/share/tv-launcher"
CHROME_DATA_DIR="${TARGET_HOME}/.config/google-chrome-tv"
mkdir -p "${CONFIG_DIR}" "${LOG_DIR}" "${CHROME_DATA_DIR}"
exec > >(tee -a "${LOG_DIR}/setup.log") 2>&1

ARG_LAUNCHER_MODE="$LAUNCHER_MODE"
ARG_LAUNCHER_URL="$LAUNCHER_URL"
ARG_LAUNCHER_IMAGE="$LAUNCHER_IMAGE"
ARG_PRIMARY_OUTPUT="$PRIMARY_OUTPUT"
ARG_DISABLE_INTERNAL_DISPLAY="$DISABLE_INTERNAL_DISPLAY"
ARG_INTERNAL_OUTPUT="$INTERNAL_OUTPUT"
ARG_AUDIO_SINK="$AUDIO_SINK"
ARG_INHIBIT_LID_SUSPEND="$INHIBIT_LID_SUSPEND"
ARG_REMOTE_PROFILE="$REMOTE_PROFILE"
ARG_NETWORK_TYPE="$NETWORK_TYPE"
ARG_NETWORK_INTERFACE="$NETWORK_INTERFACE"
ARG_NETWORK_CONNECTION="$NETWORK_CONNECTION"
ARG_NETWORK_ADDRESS_CIDR="$NETWORK_ADDRESS_CIDR"
ARG_NETWORK_GATEWAY="$NETWORK_GATEWAY"
ARG_NETWORK_DNS="$NETWORK_DNS"
load_existing
SAVED_LAUNCHER_MODE=${LAUNCHER_MODE:-local}
LAUNCHER_MODE=${ARG_LAUNCHER_MODE:-${LAUNCHER_MODE:-local}}
LAUNCHER_URL=${ARG_LAUNCHER_URL:-${LAUNCHER_URL:-}}
if [[ -n "$ARG_LAUNCHER_MODE" && "$ARG_LAUNCHER_MODE" != "$SAVED_LAUNCHER_MODE" && -z "$ARG_LAUNCHER_URL" ]]; then
  LAUNCHER_URL=""
fi
LAUNCHER_IMAGE=${ARG_LAUNCHER_IMAGE:-${LAUNCHER_IMAGE:-ghcr.io/snappond/tv-carousel-launcher:v0.0.5}}
PRIMARY_OUTPUT=${ARG_PRIMARY_OUTPUT:-${PRIMARY_OUTPUT:-}}
DISABLE_INTERNAL_DISPLAY=${ARG_DISABLE_INTERNAL_DISPLAY:-${DISABLE_INTERNAL_DISPLAY:-false}}
INTERNAL_OUTPUT=${ARG_INTERNAL_OUTPUT:-${INTERNAL_OUTPUT:-eDP-1}}
AUDIO_SINK=${ARG_AUDIO_SINK:-${AUDIO_SINK:-}}
INHIBIT_LID_SUSPEND=${ARG_INHIBIT_LID_SUSPEND:-${INHIBIT_LID_SUSPEND:-true}}
REMOTE_PROFILE=${ARG_REMOTE_PROFILE:-${REMOTE_PROFILE:-default}}
NETWORK_TYPE=${ARG_NETWORK_TYPE:-${NETWORK_TYPE:-auto}}
NETWORK_INTERFACE=${ARG_NETWORK_INTERFACE:-${NETWORK_INTERFACE:-}}
NETWORK_CONNECTION=${ARG_NETWORK_CONNECTION:-${NETWORK_CONNECTION:-}}
NETWORK_ADDRESS_CIDR=${ARG_NETWORK_ADDRESS_CIDR:-${NETWORK_ADDRESS_CIDR:-}}
NETWORK_GATEWAY=${ARG_NETWORK_GATEWAY:-${NETWORK_GATEWAY:-}}
NETWORK_DNS=${ARG_NETWORK_DNS:-${NETWORK_DNS:-}}

if [[ "$YES" != true && -t 0 ]]; then
  configure_interactively || exit 1
fi

apt-get update
export DEBIAN_FRONTEND=noninteractive
apt-get install -y openbox lightdm xserver-xorg x11-xserver-utils xdotool xbindkeys wmctrl onboard pipewire pipewire-pulse wireplumber network-manager ufw curl ca-certificates gnupg openssh-server
systemctl enable --now ssh
if ! command -v google-chrome-stable >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | gpg --dearmor -o /etc/apt/keyrings/google-chrome.gpg
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" >/etc/apt/sources.list.d/google-chrome.list
  apt-get update
  apt-get install -y google-chrome-stable
fi

if [[ -z "$LAUNCHER_URL" ]]; then
  if [[ "$LAUNCHER_MODE" == "local" ]]; then LAUNCHER_URL="http://localhost:8080"; else LAUNCHER_URL="http://${NETWORK_CONNECTION:-launcher}:8080"; fi
fi
if [[ "$LAUNCHER_MODE" == "local" ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    install -m 0755 /dev/null /tmp/docker-keyring-placeholder >/dev/null 2>&1 || true
    apt-get install -y ca-certificates curl
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo \"$UBUNTU_CODENAME\") stable" >/etc/apt/sources.list.d/docker.list
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  fi
  if ! docker compose version >/dev/null 2>&1; then
    apt-get install -y docker-compose-plugin
  fi
  systemctl enable --now docker
  usermod -aG docker "$TARGET_USER"
fi

if [[ -z "$PRIMARY_OUTPUT" ]]; then PRIMARY_OUTPUT=$(xrandr --query 2>/dev/null | awk '/ connected primary/{print $1; exit}' || true); fi
if [[ -z "$PRIMARY_OUTPUT" ]]; then PRIMARY_OUTPUT=$(xrandr --query 2>/dev/null | awk '/ connected/{print $1; exit}' || true); fi
[[ -n "$DISABLE_INTERNAL_DISPLAY" ]] || DISABLE_INTERNAL_DISPLAY=false
[[ -n "$INHIBIT_LID_SUSPEND" ]] || INHIBIT_LID_SUSPEND=true
[[ -n "$REMOTE_PROFILE" ]] || REMOTE_PROFILE=default

cat >"${CONFIG_FILE}" <<EOF
LAUNCHER_MODE=$LAUNCHER_MODE
LAUNCHER_URL=$LAUNCHER_URL
LAUNCHER_IMAGE=$LAUNCHER_IMAGE
PRIMARY_OUTPUT=${PRIMARY_OUTPUT:-}
DISABLE_INTERNAL_DISPLAY=${DISABLE_INTERNAL_DISPLAY}
INTERNAL_OUTPUT=${INTERNAL_OUTPUT:-eDP-1}
AUDIO_SINK=${AUDIO_SINK:-}
INHIBIT_LID_SUSPEND=${INHIBIT_LID_SUSPEND}
REMOTE_PROFILE=${REMOTE_PROFILE}
CHROME_USER_DATA_DIR=\$HOME/.config/google-chrome-tv
NETWORK_STATIC_ENABLED=$([[ "$NO_STATIC_IP" == true ]] && echo false || echo ${NETWORK_STATIC_ENABLED:-false})
NETWORK_TYPE=${NETWORK_TYPE:-auto}
NETWORK_INTERFACE=${NETWORK_INTERFACE:-}
NETWORK_CONNECTION=${NETWORK_CONNECTION:-}
NETWORK_ADDRESS_CIDR=${NETWORK_ADDRESS_CIDR:-}
NETWORK_GATEWAY=${NETWORK_GATEWAY:-}
NETWORK_DNS=${NETWORK_DNS:-}
EOF
chmod 600 "${CONFIG_FILE}"
export LAUNCHER_IMAGE

install -d -m 0755 "${TARGET_HOME}/.local/bin"
install -m 0755 "${SCRIPT_DIR}/kiosk_loop.sh" "${TARGET_HOME}/.local/bin/kiosk_loop.sh"
install -m 0755 "${SCRIPT_DIR}/toggle_osk.sh" "${TARGET_HOME}/.local/bin/toggle_osk.sh"
install -m 0755 "${SCRIPT_DIR}/scripts/remote_actions.sh" "${TARGET_HOME}/.local/bin/remote_actions.sh"
chown "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/.local/share"
chown -R "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.local/bin" "${CONFIG_DIR}" "${LOG_DIR}" "${CHROME_DATA_DIR}"

PROFILE_FILE="${SCRIPT_DIR}/remotes/${REMOTE_PROFILE}.conf"
if [[ -f "$PROFILE_FILE" ]]; then
  XBIND="${TARGET_HOME}/.xbindkeysrc"
  : >"${XBIND}"
  while IFS='=' read -r action keysym; do
    [[ -z "$action" || "$action" == \#* ]] && continue
    cat >>"${XBIND}" <<EOF
"${TARGET_HOME}/.local/bin/remote_actions.sh $action"
  $keysym

EOF
  done <"$PROFILE_FILE"
  chown "$TARGET_USER:$TARGET_USER" "$XBIND"
fi

mkdir -p /etc/lightdm/lightdm.conf.d
cat >/etc/lightdm/lightdm.conf.d/99-tv-kiosk.conf <<EOF
[Seat:*]
autologin-user=$TARGET_USER
autologin-user-timeout=0
greeter-session=lightdm-gtk-greeter
EOF

mkdir -p "${TARGET_HOME}/.config/openbox"
cat >"${TARGET_HOME}/.config/openbox/autostart" <<EOF
xset s off -dpms s noblank &
xbindkeys &
\$HOME/.local/bin/kiosk_loop.sh &
EOF
chown -R "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.config/openbox"

if [[ "$INHIBIT_LID_SUSPEND" == "true" ]]; then
  mkdir -p /etc/systemd/logind.conf.d
  cat >/etc/systemd/logind.conf.d/99-tv-kiosk.conf <<'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF
  systemctl restart systemd-logind
fi

if [[ "$LAUNCHER_MODE" == "local" && "$NO_STATIC_IP" == false && -n "$NETWORK_ADDRESS_CIDR" ]]; then
  network_args=(--address "$NETWORK_ADDRESS_CIDR")
  [[ -n "$NETWORK_TYPE" ]] && network_args+=(--network-type "$NETWORK_TYPE")
  [[ -n "$NETWORK_INTERFACE" ]] && network_args+=(--interface "$NETWORK_INTERFACE")
  [[ -n "$NETWORK_CONNECTION" ]] && network_args+=(--connection "$NETWORK_CONNECTION")
  [[ -n "$NETWORK_GATEWAY" ]] && network_args+=(--gateway "$NETWORK_GATEWAY")
  [[ -n "$NETWORK_DNS" ]] && network_args+=(--dns "$NETWORK_DNS")
  [[ "$YES" == true ]] && network_args+=(--yes)
  bash "${SCRIPT_DIR}/scripts/network_static.sh" "${network_args[@]}"
fi

if [[ "$LAUNCHER_MODE" == "local" ]]; then
  docker compose -f "${SCRIPT_DIR}/compose.yml" -p tv-carousel-launcher pull
  docker compose -f "${SCRIPT_DIR}/compose.yml" -p tv-carousel-launcher up -d
  ready=false
  for _ in {1..60}; do
    if curl -fsS --max-time 2 http://127.0.0.1:8080/healthz >/dev/null; then
      ready=true
      break
    fi
    sleep 2
  done
  if [[ "$ready" != true ]]; then
    echo "ランチャーの起動確認に失敗しました。Composeログ:" >&2
    docker compose -f "${SCRIPT_DIR}/compose.yml" -p tv-carousel-launcher logs --tail=80 launcher >&2 || true
    exit 1
  fi
fi
if ufw status 2>/dev/null | grep -q "Status: active"; then
  echo "ufwが有効です。SSH接続には必要に応じて sudo ufw allow 22/tcp を実行してください。"
  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    echo "他端末からランチャーを管理する場合は、必要に応じて sudo ufw allow 8080/tcp も実行してください。"
  fi
fi

echo "セットアップが完了しました。再ログインするとキオスクが起動します。"
