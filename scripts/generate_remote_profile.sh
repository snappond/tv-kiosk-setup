#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROFILE_DIR="${SCRIPT_DIR}/../remotes"
ACTIONS=(
  "ACTION_LAUNCHER_HOME:ランチャーの先頭タブへ移動"
  "ACTION_TAB_NEXT:次のタブへ移動"
  "ACTION_TAB_CLOSE:現在のタブを閉じる"
  "ACTION_FULLSCREEN:全画面表示を切り替え"
  "ACTION_TOGGLE_OSK:オンスクリーンキーボードを切り替え"
  "ACTION_BROWSER_BACK:ブラウザーで戻る"
  "ACTION_VOLUME_UP:音量を上げる"
  "ACTION_VOLUME_DOWN:音量を下げる"
  "ACTION_VOLUME_MUTE:ミュートを切り替え"
)
XEV_PID=""
CAPTURE_DIR=""
CAPTURE_FIFO=""
TMP_FILE=""
CAPTURED_KEYSYM=""

cleanup() {
  if [[ -n "$XEV_PID" ]]; then
    kill "$XEV_PID" 2>/dev/null || true
    wait "$XEV_PID" 2>/dev/null || true
  fi
  if [[ -n "$CAPTURE_DIR" ]]; then
    exec 3<&- || true
    rm -f -- "$CAPTURE_FIFO"
    rmdir "$CAPTURE_DIR" 2>/dev/null || true
  fi
  if [[ -n "$TMP_FILE" ]]; then
    rm -f -- "$TMP_FILE"
  fi
}
trap cleanup EXIT

start_capture() {
  if [[ -z "${DISPLAY:-}" ]]; then
    echo "X11のDISPLAYがありません。キオスクのX11セッションから実行してください" >&2
    return 1
  fi
  if ! command -v xev >/dev/null 2>&1 || ! command -v stdbuf >/dev/null 2>&1; then
    echo "キー取得にはxevとstdbufが必要です。sudo apt install x11-utils coreutils を実行してください" >&2
    return 1
  fi

  CAPTURE_DIR=$(mktemp -d)
  CAPTURE_FIFO="${CAPTURE_DIR}/xev-output"
  mkfifo "$CAPTURE_FIFO"
  stdbuf -oL xev -name "Remote profile key capture" -event keyboard >"$CAPTURE_FIFO" &
  XEV_PID=$!
  exec 3<"$CAPTURE_FIFO"
}

capture_next_keysym() {
  local line
  local in_keypress=false

  while IFS= read -r line <&3; do
    if [[ "$line" == *"KeyPress event"* ]]; then
      in_keypress=true
      continue
    fi
    if [[ "$in_keypress" == true ]]; then
      if [[ "$line" =~ keysym[[:space:]]+0x[[:xdigit:]]+,[[:space:]]*([^,\)]*) ]]; then
        CAPTURED_KEYSYM=${BASH_REMATCH[1]}
        return 0
      fi
      if [[ "$line" == *" event"* ]]; then
        in_keypress=false
      fi
    fi
  done

  echo "xevが終了したため、キーを取得できませんでした" >&2
  return 1
}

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

echo "割り当てる操作はEnter、スキップはs、残りを終了する場合はqを入力します。"
echo "キー取得ウィンドウにフォーカスして、割り当てたいリモコンボタンを押してください。"

mappings=()
finished=false
for item in "${ACTIONS[@]}"; do
  action="${item%%:*}"
  description="${item#*:}"
  while true; do
    if ! read -r -p "${action} (${description}) [Enter/s/q]: " answer; then
      echo "操作の入力を読み取れません: $action" >&2
      exit 1
    fi
    case "$answer" in
      "")
        if [[ -z "$XEV_PID" ]] && ! start_capture; then
          exit 1
        fi
        echo "キー取得ウィンドウをクリックし、リモコンのボタンを1回押してください。"
        if ! capture_next_keysym; then
          exit 1
        fi
        if [[ "$CAPTURED_KEYSYM" == "NoSymbol" ]] || [[ ! "$CAPTURED_KEYSYM" =~ ^[[:alnum:]_+-]+$ ]]; then
          echo "有効なkeysymを取得できませんでした: $CAPTURED_KEYSYM" >&2
          continue
        fi
        mappings+=("${action}=${CAPTURED_KEYSYM}")
        echo "取得しました: $CAPTURED_KEYSYM"
        break
        ;;
      s|S)
        break
        ;;
      q|Q)
        finished=true
        break
        ;;
      *)
        echo "Enter、s、qのいずれかを入力してください" >&2
        ;;
    esac
  done
  [[ "$finished" == true ]] && break
done

if [[ ${#mappings[@]} -eq 0 ]]; then
  echo "キーが割り当てられていないため、プロファイルを作成しません" >&2
  exit 1
fi

TMP_FILE=$(mktemp "${PROFILE_DIR}/.${profile_name}.XXXXXX")
printf '%s\n' "${mappings[@]}" >"$TMP_FILE"
mv -f -- "$TMP_FILE" "$profile_file"
TMP_FILE=""
echo "プロファイルを作成しました: $profile_file"
