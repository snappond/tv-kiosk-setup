#!/usr/bin/env bash
set -euo pipefail

SETUP_RELEASE_TAG="v0.0.17"
PROJECT_NAME="tv-carousel-launcher"
YES=false
CLEANUP_OLD_VERSIONS=false

usage() {
  printf 'Usage: sudo bash uninstall.sh [--yes | --cleanup-old-versions]\n'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --yes) YES=true; shift ;;
    --cleanup-old-versions) CLEANUP_OLD_VERSIONS=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown argument: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ $EUID -ne 0 ]]; then
  printf 'Run uninstall with sudo.\n' >&2
  exit 1
fi

if [[ "$CLEANUP_OLD_VERSIONS" == true ]]; then
  setup_root="/opt/tv-kiosk-setup"
  if [[ -d "$setup_root" ]]; then
    for version_dir in "$setup_root"/v*; do
      [[ -d "$version_dir" ]] || continue
      version=${version_dir##*/}
      [[ "$version" =~ ^v[0-9]+(\.[0-9]+)*$ ]] || continue
      [[ "$version" == "$SETUP_RELEASE_TAG" ]] && continue
      rm -rf -- "$version_dir"
    done
    if [[ -z "$(ls -A "$setup_root")" ]]; then
      rmdir "$setup_root"
    fi
  fi
  printf 'Removed outdated kiosk setup files; configuration and Docker data were preserved.\n'
  exit 0
fi

TARGET_USER="${SUDO_USER:-}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
  printf 'Could not determine the kiosk user. Run with sudo from that user.\n' >&2
  exit 1
fi

TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
if [[ -z "$TARGET_HOME" || ! -d "$TARGET_HOME" ]]; then
  printf 'Could not find the home directory for %s.\n' "$TARGET_USER" >&2
  exit 1
fi

if [[ "$YES" != true ]]; then
  if [[ ! -t 0 ]]; then
    printf 'Use --yes to confirm uninstall without an interactive terminal.\n' >&2
    exit 1
  fi
  cat <<EOF
This removes the ${PROJECT_NAME} containers, its Docker image and volume,
and the kiosk setup files/configuration for ${TARGET_USER}.
The Docker engine, other Docker projects, Chrome profile, and network settings
will be left untouched. Data in the launcher Docker volume will be deleted.
EOF
  read -r -p "Continue? [y/N] " answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) printf 'Uninstall cancelled.\n'; exit 0 ;;
  esac
fi

if command -v docker >/dev/null 2>&1; then
  if ! docker info >/dev/null 2>&1; then
    printf 'Docker is installed but its daemon is not available; start Docker and retry.\n' >&2
    exit 1
  fi

  containers=()
  mapfile -t containers < <(docker ps -aq --filter "label=com.docker.compose.project=${PROJECT_NAME}")
  image_refs=()
  for container in "${containers[@]}"; do
    image_ref=$(docker inspect --format '{{.Config.Image}}' "$container")
    [[ -n "$image_ref" ]] && image_refs+=("$image_ref")
  done

  config_file="${TARGET_HOME}/.config/tv-launcher/config.env"
  if [[ -r "$config_file" ]]; then
    configured_image=$(sed -n 's/^LAUNCHER_IMAGE=//p' "$config_file" | head -n 1)
    if [[ -n "$configured_image" ]]; then
      image_refs+=("$configured_image")
    fi
  fi

  if [[ ${#containers[@]} -gt 0 ]]; then
    docker rm -f "${containers[@]}"
  fi

  volumes=()
  mapfile -t volumes < <(docker volume ls -q --filter "label=com.docker.compose.project=${PROJECT_NAME}")
  if [[ ${#volumes[@]} -gt 0 ]]; then
    docker volume rm "${volumes[@]}"
  fi

  networks=()
  mapfile -t networks < <(docker network ls -q --filter "label=com.docker.compose.project=${PROJECT_NAME}")
  if [[ ${#networks[@]} -gt 0 ]]; then
    docker network rm "${networks[@]}"
  fi

  unique_images=()
  for image_ref in "${image_refs[@]}"; do
    already_seen=false
    for existing_image in "${unique_images[@]}"; do
      if [[ "$existing_image" == "$image_ref" ]]; then
        already_seen=true
        break
      fi
    done
    [[ "$already_seen" == true ]] || unique_images+=("$image_ref")
  done

  for image_ref in "${unique_images[@]}"; do
    if ! docker image inspect "$image_ref" >/dev/null 2>&1; then
      continue
    fi
    remaining_containers=()
    mapfile -t remaining_containers < <(docker ps -aq --filter "ancestor=${image_ref}")
    if [[ ${#remaining_containers[@]} -gt 0 ]]; then
      printf 'Keeping image %s because another container still uses it.\n' "$image_ref"
    else
      docker image rm "$image_ref"
    fi
  done
else
  printf 'Docker is not installed; skipping Docker cleanup.\n'
fi

rm -f \
  /etc/lightdm/lightdm.conf.d/99-tv-kiosk.conf \
  /etc/systemd/logind.conf.d/99-tv-kiosk.conf

if [[ -f "${TARGET_HOME}/.xbindkeysrc" ]] &&
  grep -Fq "${TARGET_HOME}/.local/bin/remote_actions.sh" "${TARGET_HOME}/.xbindkeysrc"; then
  xbindkeys_tmp=$(mktemp "${TARGET_HOME}/.xbindkeysrc.XXXXXX")
  awk '
    /^[[:space:]]*".*\/\.local\/bin\/remote_actions\.sh/ { skip_next = 1; next }
    skip_next { skip_next = 0; next }
    { print }
  ' "${TARGET_HOME}/.xbindkeysrc" >"$xbindkeys_tmp"
  if [[ -s "$xbindkeys_tmp" ]]; then
    chmod --reference="${TARGET_HOME}/.xbindkeysrc" "$xbindkeys_tmp"
    chown "$TARGET_USER" "$xbindkeys_tmp"
    mv "$xbindkeys_tmp" "${TARGET_HOME}/.xbindkeysrc"
  else
    rm -f "$xbindkeys_tmp" "${TARGET_HOME}/.xbindkeysrc"
  fi
fi
rm -rf "${TARGET_HOME}/.config/tv-launcher" "${TARGET_HOME}/.local/share/tv-launcher"
rm -f \
  "${TARGET_HOME}/.local/bin/kiosk_loop.sh" \
  "${TARGET_HOME}/.local/bin/toggle_osk.sh" \
  "${TARGET_HOME}/.local/bin/apply_display_audio.sh" \
  "${TARGET_HOME}/.local/bin/i18n.sh" \
  "${TARGET_HOME}/.local/bin/remote_actions.sh"
if [[ -d "${TARGET_HOME}/.local/bin" ]] && [[ -z "$(ls -A "${TARGET_HOME}/.local/bin")" ]]; then
  rmdir "${TARGET_HOME}/.local/bin"
fi
autostart_file="${TARGET_HOME}/.config/openbox/autostart"
if [[ -f "$autostart_file" ]]; then
  sed -i \
    -e '\|^xset s off -dpms s noblank &$|d' \
    -e '\|apply_display_audio\.sh|d' \
    -e '\|^xbindkeys &$|d' \
    -e '\|kiosk_loop\.sh|d' \
    "$autostart_file"
  [[ -s "$autostart_file" ]] || rm -f "$autostart_file"
fi
if [[ -d "${TARGET_HOME}/.config/openbox" ]] && [[ -z "$(ls -A "${TARGET_HOME}/.config/openbox")" ]]; then
  rmdir "${TARGET_HOME}/.config/openbox"
fi

bootstrap_dir="/opt/tv-kiosk-setup/${SETUP_RELEASE_TAG}"
if [[ -d "$bootstrap_dir" ]]; then
  rm -rf -- "$bootstrap_dir"
  if [[ -d /opt/tv-kiosk-setup ]] && [[ -z "$(ls -A /opt/tv-kiosk-setup)" ]]; then
    rmdir /opt/tv-kiosk-setup
  fi
fi

if systemctl is-active --quiet systemd-logind; then
  systemctl restart systemd-logind
fi
if systemctl is-active --quiet lightdm; then
  systemctl restart lightdm
fi

printf 'Kiosk setup removed for %s. Docker itself and the Chrome profile were preserved.\n' "$TARGET_USER"
