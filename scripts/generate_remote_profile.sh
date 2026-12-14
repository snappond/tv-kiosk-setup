#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROFILE_DIR="${SCRIPT_DIR}/../remotes"
ACTIONS=(
  ACTION_LAUNCHER_HOME
  ACTION_TAB_NEXT
  ACTION_TAB_CLOSE
  ACTION_FULLSCREEN
  ACTION_TOGGLE_OSK
  ACTION_BROWSER_BACK
  ACTION_VOLUME_UP
  ACTION_VOLUME_DOWN
  ACTION_VOLUME_MUTE
)

if [[ ! -d "$PROFILE_DIR" ]]; then
  echo "リモコンプロファイルのディレクトリがありません: $PROFILE_DIR" >&2
  exit 1
fi
PROFILE_DIR=$(cd "$PROFILE_DIR" && pwd)

if ! read -r -p "プロファイル名: " profile_name; then
  echo "プロファイル名を読み取れません" >&2
  exit 1
fi
if [[ ! "$profile_name" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]*$ ]]; then
  echo "プロファイル名は英数字、ハイフン、アンダースコアで指定してください" >&2
  exit 1
fi

profile_file="${PROFILE_DIR}/${profile_name}.conf"
if [[ -e "$profile_file" ]]; then
  if ! read -r -p "${profile_file} は既にあります。上書きしますか? [y/N] " answer; then
    echo "上書き確認の入力を読み取れません" >&2
    exit 1
  fi
  if [[ ! "$answer" =~ ^[Yy]$ ]]; then
    echo "キャンセルしました"
    exit 0
  fi
fi

mappings=()
for action in "${ACTIONS[@]}"; do
  if ! read -r -p "${action} のkeysym（空欄でスキップ）: " keysym; then
    echo "keysymの入力を読み取れません: $action" >&2
    exit 1
  fi
  [[ -z "$keysym" ]] && continue
  if [[ ! "$keysym" =~ ^[[:alnum:]_+-]+$ ]]; then
    echo "無効なkeysymです: $keysym" >&2
    exit 1
  fi
  mappings+=("${action}=${keysym}")
done

if [[ ${#mappings[@]} -eq 0 ]]; then
  echo "keysymが1つも指定されていないため、プロファイルを作成しません" >&2
  exit 1
fi

tmp_file=$(mktemp "${PROFILE_DIR}/.${profile_name}.XXXXXX")
trap 'rm -f -- "$tmp_file"' EXIT
printf '%s\n' "${mappings[@]}" >"$tmp_file"
mv -f -- "$tmp_file" "$profile_file"
trap - EXIT
echo "プロファイルを作成しました: $profile_file"
