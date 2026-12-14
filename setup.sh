#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ORIGINAL_ARGS=("$@")
SETUP_RELEASE_TAG="v0.0.19"
REQUIRED_SETUP_FILES=(
  "compose.yml"
  "kiosk_loop.sh"
  "toggle_osk.sh"
  "scripts/apply_display_audio.sh"
  "scripts/i18n.sh"
  "scripts/network_static.sh"
  "scripts/remote_actions.sh"
  "uninstall.sh"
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

if [[ -r "${SCRIPT_DIR}/scripts/i18n.sh" ]]; then
  # shellcheck disable=SC1091
  source "${SCRIPT_DIR}/scripts/i18n.sh"
  tv_kiosk_load_language
fi

setup_print() {
  if declare -F tv_kiosk_print >/dev/null 2>&1; then
    tv_kiosk_print "$@"
    return
  fi

  local key=$1
  shift
  case "$key" in
    setup.usage_heading) printf '%s\n' "Usage / 使い方: sudo ./setup.sh [options / オプション]" ;;
    setup.usage_interactive) printf '%s\n' "Run in a terminal for interactive setup / 対話式設定は端末から実行してください (--yes で省略できます)" ;;
    setup.unknown_argument) printf 'Unknown argument / 不明な引数: %s\n' "$1" ;;
    setup.option_value_missing) printf 'Missing value / 値がありません: %s\n' "$1" ;;
    setup.arch_unsupported) printf '%s\n' "This setup supports x86_64 only / このセットアップはx86_64専用です" ;;
    setup.os_info_missing) printf '%s\n' "Could not read OS information / OS情報を読み込めません" ;;
    setup.os_version_warning) printf 'Warning: unsupported OS %s / 警告: サポート対象外のOSです (%s)\n' "$1" "$1" ;;
    setup.sudo_required) printf '%s\n' "Run setup with sudo / セットアップにはsudoで実行してください" ;;
    setup.bootstrap_start) printf '%s\n' "Required setup files are missing; downloading from GitHub / セットアップに必要なファイルがないためGitHubから取得します" ;;
    setup.download_tool_missing) printf '%s\n' "curl, wget, or python3 is required / ダウンロードにはcurl、wget、またはpython3が必要です" ;;
    setup.archive_invalid) printf '%s\n' "Invalid setup archive / ダウンロードしたセットアップファイルの構成が不正です" ;;
    setup.extract_failed) printf 'Could not extract setup files to %s / セットアップファイルを展開できません: %s\n' "$1" "$1" ;;
    setup.bootstrap_rerun) printf 'Rerunning setup from %s / 取得したセットアップ一式から再実行します: %s\n' "$1" "$1" ;;
    setup.target_user_missing) printf '%s\n' "Could not determine target user / 対象ユーザーを特定できません" ;;
    setup.static_ip_failed) printf '%s\n' "Static IP setup failed / 固定IPの設定に失敗しました" ;;
    *) printf 'Unknown message key: %s\n' "$key" ;;
  esac
}

usage() {
  setup_print setup.usage_heading
  cat <<'EOF'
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
  setup_print setup.usage_interactive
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
    --launcher-mode|--launcher-url|--launcher-image|--primary-output|--disable-internal-display|--internal-output|--audio-sink|--lid-inhibit|--remote-profile|--network-type|--interface|--connection|--address|--gateway|--dns)
      if [[ $# -lt 2 || -z "$2" ]]; then
        setup_print setup.option_value_missing "$1" >&2
        usage
        exit 2
      fi
      ;;
  esac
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
    *) setup_print setup.unknown_argument "$1" >&2; usage; exit 2 ;;
  esac
done

load_existing() {
  [[ -f "$CONFIG_FILE" ]] || return 0
  # shellcheck disable=SC1090
  source "$CONFIG_FILE"
}

ask_value() {
  local label=$1
  local default=$2
  local value
  if ! read -r -p "${label} [${default}]: " value; then
    tv_kiosk_print wizard.read_error "$label" >&2
    return 1
  fi
  REPLY=${value:-$default}
}

ask_choice() {
  local prompt_key=$1
  local default=$2
  shift 2
  local -a values=() labels=()
  local item choice default_number=1 i

  for item in "$@"; do
    values+=("${item%%=*}")
    labels+=("${item#*=}")
  done
  for i in "${!values[@]}"; do
    printf '  %d) %s\n' "$((i + 1))" "${labels[i]}"
    if [[ "${values[i]}" == "$default" ]]; then
      default_number=$((i + 1))
    fi
  done

  while true; do
    if ! read -r -p "$(tv_kiosk_message wizard.choice_prompt "$default_number")" choice; then
      tv_kiosk_print wizard.read_error "$(tv_kiosk_message "$prompt_key")" >&2
      return 1
    fi
    choice=${choice:-$default_number}
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#values[@]} )); then
      REPLY=${values[choice-1]}
      return 0
    fi
    tv_kiosk_print wizard.choice_invalid "${#values[@]}" >&2
  done
}

configure_interactively() {
  local configured_mode=$LAUNCHER_MODE
  local url_default
  local image_default
  local profile_file
  local profile_name
  local profile_valid
  local confirm
  local available_profiles=()
  local profile_choices=()

  tv_kiosk_select_language || return 1

  tv_kiosk_print wizard.header

  ask_choice wizard.mode_prompt "$LAUNCHER_MODE" \
    "local=$(tv_kiosk_message wizard.mode_local)" \
    "remote=$(tv_kiosk_message wizard.mode_remote)" || return 1
  LAUNCHER_MODE=$REPLY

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
    ask_value "$(tv_kiosk_message wizard.url_prompt)" "$url_default" || return 1
    if [[ "$REPLY" =~ ^https?://[^[:space:]]+$ ]]; then
      LAUNCHER_URL=$REPLY
      break
    fi
    tv_kiosk_print wizard.url_invalid >&2
  done

  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    image_default=$LAUNCHER_IMAGE
    while true; do
      ask_value "$(tv_kiosk_message wizard.image_prompt)" "$image_default" || return 1
      if [[ -n "$REPLY" && ! "$REPLY" =~ [[:space:]] ]]; then
        LAUNCHER_IMAGE=$REPLY
        break
      fi
      tv_kiosk_print wizard.image_invalid >&2
    done
  fi

  ask_value "$(tv_kiosk_message wizard.primary_output_prompt)" "${PRIMARY_OUTPUT:-auto}" || return 1
  PRIMARY_OUTPUT=$REPLY
  [[ "$PRIMARY_OUTPUT" == "auto" ]] && PRIMARY_OUTPUT=""

  ask_choice wizard.internal_display_prompt "$DISABLE_INTERNAL_DISPLAY" \
    "false=$(tv_kiosk_message wizard.no)" \
    "true=$(tv_kiosk_message wizard.yes)" || return 1
  DISABLE_INTERNAL_DISPLAY=$REPLY
  if [[ "$DISABLE_INTERNAL_DISPLAY" == "true" ]]; then
    ask_value "$(tv_kiosk_message wizard.internal_output_prompt)" "$INTERNAL_OUTPUT" || return 1
    INTERNAL_OUTPUT=$REPLY
  fi

  ask_value "$(tv_kiosk_message wizard.audio_sink_prompt)" "${AUDIO_SINK:-auto}" || return 1
  AUDIO_SINK=$REPLY
  [[ "$AUDIO_SINK" == "auto" ]] && AUDIO_SINK=""

  ask_choice wizard.lid_prompt "$INHIBIT_LID_SUSPEND" \
    "true=$(tv_kiosk_message wizard.yes)" \
    "false=$(tv_kiosk_message wizard.no)" || return 1
  INHIBIT_LID_SUSPEND=$REPLY

  for profile_file in "${SCRIPT_DIR}"/remotes/*.conf; do
    [[ -f "$profile_file" ]] || continue
    profile_name=${profile_file##*/}
    available_profiles+=("${profile_name%.conf}")
  done
  if [[ ${#available_profiles[@]} -eq 0 ]]; then
    tv_kiosk_print wizard.no_profiles >&2
    return 1
  fi
  profile_valid=false
  for profile_name in "${available_profiles[@]}"; do
    [[ "$REMOTE_PROFILE" == "$profile_name" ]] && profile_valid=true
    profile_choices+=("${profile_name}=${profile_name}")
  done
  [[ "$profile_valid" == true ]] || REMOTE_PROFILE=${available_profiles[0]}
  ask_choice wizard.profile_prompt "$REMOTE_PROFILE" "${profile_choices[@]}" || return 1
  REMOTE_PROFILE=$REPLY

  echo
  tv_kiosk_print wizard.summary
  tv_kiosk_print wizard.mode_summary "$LAUNCHER_MODE"
  tv_kiosk_print wizard.url_summary "$LAUNCHER_URL"
  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    tv_kiosk_print wizard.image_summary "$LAUNCHER_IMAGE"
  fi
  tv_kiosk_print wizard.primary_output_summary "${PRIMARY_OUTPUT:-$(tv_kiosk_message wizard.auto)}"
  tv_kiosk_print wizard.internal_display_summary "$DISABLE_INTERNAL_DISPLAY" "$INTERNAL_OUTPUT"
  tv_kiosk_print wizard.audio_sink_summary "${AUDIO_SINK:-$(tv_kiosk_message wizard.system_default)}"
  tv_kiosk_print wizard.lid_summary "$INHIBIT_LID_SUSPEND"
  tv_kiosk_print wizard.profile_summary "$REMOTE_PROFILE"
  while true; do
    if ! read -r -p "$(tv_kiosk_message wizard.confirm_prompt)" confirm; then
      tv_kiosk_print wizard.confirm_error >&2
      return 1
    fi
    case "$confirm" in
      ""|y|Y) break ;;
      n|N) tv_kiosk_print wizard.cancel; exit 0 ;;
      *) tv_kiosk_print wizard.confirm_invalid >&2 ;;
    esac
  done
}

if [[ "$(uname -m)" != "x86_64" ]]; then setup_print setup.arch_unsupported >&2; exit 1; fi
if [[ ! -r /etc/os-release ]]; then setup_print setup.os_info_missing >&2; exit 1; fi
source /etc/os-release
ubuntu_major="${VERSION_ID:-}"
ubuntu_major="${ubuntu_major%%.*}"
if [[ "${ID:-}" != "ubuntu" ]] || [[ ! "$ubuntu_major" =~ ^[0-9]+$ ]] || (( 10#$ubuntu_major < 24 )); then
  setup_print setup.os_version_warning "${PRETTY_NAME:-unknown}" >&2
fi

if [[ $EUID -ne 0 ]]; then setup_print setup.sudo_required; exit 1; fi

if ! setup_files_present "$SCRIPT_DIR"; then
  setup_print setup.bootstrap_start
  bootstrap_dir="/opt/tv-kiosk-setup/${SETUP_RELEASE_TAG}"
  if ! setup_files_present "$bootstrap_dir"; then
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1 && ! command -v python3 >/dev/null 2>&1; then
      setup_print setup.download_tool_missing >&2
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
      setup_print setup.archive_invalid >&2
      exit 1
    fi
    install -d -m 0755 "$bootstrap_dir"
    cp -a "${source_dir}/." "${bootstrap_dir}/"
  fi
  if ! setup_files_present "$bootstrap_dir"; then
    setup_print setup.extract_failed "$bootstrap_dir" >&2
    exit 1
  fi
  bash "${bootstrap_dir}/uninstall.sh" --cleanup-old-versions
  setup_print setup.bootstrap_rerun "$bootstrap_dir"
  bash "${bootstrap_dir}/setup.sh" "${ORIGINAL_ARGS[@]}"
  exit $?
fi

TARGET_USER="${SUDO_USER:-${USER:-}}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then setup_print setup.target_user_missing; exit 1; fi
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
tv_kiosk_load_language "$CONFIG_FILE"
SAVED_LAUNCHER_MODE=${LAUNCHER_MODE:-local}
LAUNCHER_MODE=${ARG_LAUNCHER_MODE:-${LAUNCHER_MODE:-local}}
LAUNCHER_URL=${ARG_LAUNCHER_URL:-${LAUNCHER_URL:-}}
if [[ -n "$ARG_LAUNCHER_MODE" && "$ARG_LAUNCHER_MODE" != "$SAVED_LAUNCHER_MODE" && -z "$ARG_LAUNCHER_URL" ]]; then
  LAUNCHER_URL=""
fi
LAUNCHER_IMAGE=${ARG_LAUNCHER_IMAGE:-${LAUNCHER_IMAGE:-ghcr.io/snappond/tv-carousel-launcher:v0.0.8}}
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
NETWORK_STATIC_ENABLED=false
if [[ "$LAUNCHER_MODE" == "local" && "$NO_STATIC_IP" == false ]]; then
  NETWORK_STATIC_ENABLED=true
fi
export UI_LANGUAGE

if [[ "$YES" != true && -t 0 ]]; then
  configure_interactively || exit 1
fi

apt-get update
export DEBIAN_FRONTEND=noninteractive
apt-get install -y openbox lightdm xserver-xorg x11-xserver-utils dmz-cursor-theme xdotool xbindkeys wmctrl onboard pipewire pipewire-pulse wireplumber network-manager ufw curl ca-certificates gnupg openssh-server python3 iputils-arping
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
UI_LANGUAGE=${UI_LANGUAGE}
CHROME_USER_DATA_DIR=\$HOME/.config/google-chrome-tv
NETWORK_STATIC_ENABLED=${NETWORK_STATIC_ENABLED}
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
install -m 0755 "${SCRIPT_DIR}/scripts/apply_display_audio.sh" "${TARGET_HOME}/.local/bin/apply_display_audio.sh"
install -m 0755 "${SCRIPT_DIR}/scripts/i18n.sh" "${TARGET_HOME}/.local/bin/i18n.sh"
install -m 0755 "${SCRIPT_DIR}/scripts/remote_actions.sh" "${TARGET_HOME}/.local/bin/remote_actions.sh"
chown "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/.local/share"
chown -R "$TARGET_USER:$TARGET_USER" "${TARGET_HOME}/.local/bin" "${CONFIG_DIR}" "${LOG_DIR}" "${CHROME_DATA_DIR}"

PROFILE_FILE="${SCRIPT_DIR}/remotes/${REMOTE_PROFILE}.conf"
if [[ -f "$PROFILE_FILE" ]]; then
  XBIND="${TARGET_HOME}/.xbindkeysrc"
  : >"${XBIND}"
  while IFS='=' read -r action keysym; do
    [[ -z "$action" || "$action" == \#* ]] && continue
    if [[ "$action" == ACTION_SELECT && ( "$keysym" == Return || "$keysym" == KP_Enter ) ]]; then
      continue
    fi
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
"\$HOME/.local/bin/apply_display_audio.sh" &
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
elif [[ -f /etc/systemd/logind.conf.d/99-tv-kiosk.conf ]]; then
  rm -f /etc/systemd/logind.conf.d/99-tv-kiosk.conf
  systemctl restart systemd-logind
fi

if [[ "$LAUNCHER_MODE" == "local" ]]; then
  network_args=()
  [[ -n "$NETWORK_TYPE" ]] && network_args+=(--network-type "$NETWORK_TYPE")
  [[ -n "$NETWORK_INTERFACE" ]] && network_args+=(--interface "$NETWORK_INTERFACE")
  [[ -n "$NETWORK_CONNECTION" ]] && network_args+=(--connection "$NETWORK_CONNECTION")
  [[ -n "$NETWORK_ADDRESS_CIDR" ]] && network_args+=(--address "$NETWORK_ADDRESS_CIDR")
  [[ -n "$NETWORK_GATEWAY" ]] && network_args+=(--gateway "$NETWORK_GATEWAY")
  [[ -n "$NETWORK_DNS" ]] && network_args+=(--dns "$NETWORK_DNS")
  [[ "$NO_STATIC_IP" == true ]] && network_args+=(--no-static-ip)
  [[ "$YES" == true || ! -t 0 ]] && network_args+=(--yes)
  if ! bash "${SCRIPT_DIR}/scripts/network_static.sh" "${network_args[@]}"; then
    NETWORK_STATIC_ENABLED=false
    sed -i 's/^NETWORK_STATIC_ENABLED=.*/NETWORK_STATIC_ENABLED=false/' "$CONFIG_FILE"
    setup_print setup.static_ip_failed >&2
  fi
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
    setup_print setup.launcher_health_failed >&2
    docker compose -f "${SCRIPT_DIR}/compose.yml" -p tv-carousel-launcher logs --tail=80 launcher >&2 || true
    exit 1
  fi
fi
if ufw status 2>/dev/null | grep -q "Status: active"; then
  setup_print setup.ufw_ssh
  if [[ "$LAUNCHER_MODE" == "local" ]]; then
    setup_print setup.ufw_launcher
  fi
fi

bash "${SCRIPT_DIR}/uninstall.sh" --cleanup-old-versions
setup_print setup.complete
