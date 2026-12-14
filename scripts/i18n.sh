#!/usr/bin/env bash

tv_kiosk_detect_language() {
  local locale=${LC_ALL:-${LC_MESSAGES:-${LANG:-C}}}
  if [[ "$locale" == ja* ]]; then
    printf 'ja'
  else
    printf 'en'
  fi
}

tv_kiosk_config_file() {
  local config_home=${HOME:-/root}
  if [[ -n "${TV_KIOSK_CONFIG_FILE:-}" ]]; then
    printf '%s' "$TV_KIOSK_CONFIG_FILE"
    return
  fi
  if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]] && command -v getent >/dev/null 2>&1; then
    config_home=$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6 || true)
    [[ -n "$config_home" ]] || config_home=${HOME:-/root}
  fi
  printf '%s/.config/tv-launcher/config.env' "$config_home"
}

tv_kiosk_load_language() {
  local config_file=${1:-$(tv_kiosk_config_file)}
  local saved_language=""

  if [[ "${UI_LANGUAGE:-}" == ja || "${UI_LANGUAGE:-}" == en ]]; then
    TV_KIOSK_LANGUAGE_SOURCE=environment
  else
    if [[ -r "$config_file" ]]; then
      saved_language=$(sed -n 's/^UI_LANGUAGE=//p' "$config_file" | head -n 1)
      saved_language=${saved_language#\"}
      saved_language=${saved_language%\"}
      saved_language=${saved_language#\'}
      saved_language=${saved_language%\'}
    fi
    if [[ "$saved_language" == ja || "$saved_language" == en ]]; then
      UI_LANGUAGE=$saved_language
      TV_KIOSK_LANGUAGE_SOURCE=config
    else
      UI_LANGUAGE=$(tv_kiosk_detect_language)
      TV_KIOSK_LANGUAGE_SOURCE=locale
    fi
  fi
  export UI_LANGUAGE
}

tv_kiosk_select_language() {
  local default_number=2
  local choice
  [[ "${UI_LANGUAGE:-}" == ja ]] && default_number=1
  while true; do
    if ! read -r -p "Language / 表示言語 [1=日本語, 2=English] (default ${default_number}): " choice; then
      tv_kiosk_print language.read_error >&2
      return 1
    fi
    case "${choice:-$default_number}" in
      1|ja|Japanese|日本語) UI_LANGUAGE=ja ;;
      2|en|English) UI_LANGUAGE=en ;;
      *) tv_kiosk_print language.invalid >&2; continue ;;
    esac
    export UI_LANGUAGE
    TV_KIOSK_LANGUAGE_SOURCE=selection
    return 0
  done
}

tv_kiosk_message() {
  local key=$1
  shift
  case "${UI_LANGUAGE:-en}:$key" in
    en:setup.usage_heading) printf '%s' "Usage: sudo ./setup.sh [options]" ;;
    ja:setup.usage_heading) printf '%s' "使い方: sudo ./setup.sh [オプション]" ;;
    en:setup.usage_interactive) printf '%s' "Interactive prompts run in a terminal; use --yes to skip them." ;;
    ja:setup.usage_interactive) printf '%s' "端末から実行すると対話式設定を行います。省略するには --yes を指定してください。" ;;
    en:setup.option_value_missing) printf 'Missing value for option: %s' "$1" ;;
    ja:setup.option_value_missing) printf 'オプションの値がありません: %s' "$1" ;;
    en:setup.unknown_argument) printf 'Unknown argument: %s' "$1" ;;
    ja:setup.unknown_argument) printf '不明な引数です: %s' "$1" ;;
    en:setup.arch_unsupported) printf '%s' "This setup supports x86_64 only." ;;
    ja:setup.arch_unsupported) printf '%s' "このセットアップはx86_64専用です" ;;
    en:setup.os_info_missing) printf '%s' "Could not read OS information." ;;
    ja:setup.os_info_missing) printf '%s' "OS情報を読み込めません" ;;
    en:setup.os_version_warning) printf 'Warning: Ubuntu 24 or later is required; continuing on %s.' "$1" ;;
    ja:setup.os_version_warning) printf '警告: Ubuntu 24未満またはUbuntu以外の環境です (%s)' "$1" ;;
    en:setup.sudo_required) printf '%s' "Run setup with sudo." ;;
    ja:setup.sudo_required) printf '%s' "セットアップにはsudoで実行してください" ;;
    en:setup.bootstrap_start) printf '%s' "Required setup files are missing; downloading them from GitHub." ;;
    ja:setup.bootstrap_start) printf '%s' "セットアップに必要なファイルが見つからないため、GitHubから取得します。" ;;
    en:setup.download_tool_missing) printf '%s' "curl, wget, or python3 is required to download setup files." ;;
    ja:setup.download_tool_missing) printf '%s' "ダウンロードに必要なcurl、wget、またはpython3がありません" ;;
    en:setup.archive_invalid) printf '%s' "The downloaded setup archive has an invalid structure." ;;
    ja:setup.archive_invalid) printf '%s' "ダウンロードしたセットアップファイルの構成が不正です" ;;
    en:setup.extract_failed) printf 'Could not extract setup files to: %s' "$1" ;;
    ja:setup.extract_failed) printf 'セットアップファイルの展開に失敗しました: %s' "$1" ;;
    en:setup.bootstrap_rerun) printf 'Rerunning setup from the downloaded files: %s' "$1" ;;
    ja:setup.bootstrap_rerun) printf '取得したセットアップ一式から再実行します: %s' "$1" ;;
    en:setup.target_user_missing) printf '%s' "Could not determine the target user." ;;
    ja:setup.target_user_missing) printf '%s' "対象ユーザーを特定できません" ;;
    en:setup.launcher_health_failed) printf '%s' "Launcher startup check failed. Compose logs:" ;;
    ja:setup.launcher_health_failed) printf '%s' "ランチャーの起動確認に失敗しました。Composeログ:" ;;
    en:setup.ufw_ssh) printf '%s' "UFW is active. If needed, allow SSH with: sudo ufw allow 22/tcp" ;;
    ja:setup.ufw_ssh) printf '%s' "ufwが有効です。SSH接続には必要に応じて sudo ufw allow 22/tcp を実行してください。" ;;
    en:setup.ufw_launcher) printf '%s' "To manage the launcher from other devices, allow port 8080 if needed: sudo ufw allow 8080/tcp" ;;
    ja:setup.ufw_launcher) printf '%s' "他端末からランチャーを管理する場合は、必要に応じて sudo ufw allow 8080/tcp も実行してください。" ;;
    en:setup.static_ip_failed) printf '%s' "WARNING: Static IP setup did not complete. Setup will continue, but other devices may not reliably reach this host. Configure a DHCP reservation or retry the network setup." ;;
    ja:setup.static_ip_failed) printf '%s' "警告: 固定IPを設定できませんでした。セットアップは続行しますが、他端末から安定して接続できない可能性があります。ルーターでDHCP予約を設定するか、ネットワーク設定を再実行してください。" ;;
    en:setup.complete) printf '%s' "Setup is complete. The kiosk will start after you log in again." ;;
    ja:setup.complete) printf '%s' "セットアップが完了しました。再ログインするとキオスクが起動します。" ;;

    en:language.read_error) printf '%s' "Could not read the language selection." ;;
    ja:language.read_error) printf '%s' "言語選択を読み取れません" ;;
    en:language.invalid) printf '%s' "Enter 1 (Japanese) or 2 (English)." ;;
    ja:language.invalid) printf '%s' "1 (日本語) または 2 (English) を入力してください" ;;

    en:wizard.header) printf '%s' "Choose the kiosk settings. Saved values are shown as defaults; press Enter to keep them." ;;
    ja:wizard.header) printf '%s' "キオスクの設定を選択してください。保存済みの値が初期値として表示され、Enterでそのまま使えます。" ;;
    en:wizard.choice_prompt) printf 'Select a number [default %s]: ' "$1" ;;
    ja:wizard.choice_prompt) printf '番号を選択してください [既定値 %s]: ' "$1" ;;
    en:wizard.choice_invalid) printf 'Enter a number from 1 to %s.' "$1" ;;
    ja:wizard.choice_invalid) printf '1から%sまでの番号を入力してください' "$1" ;;
    en:wizard.mode_local) printf '%s' "Local launcher on this PC" ;;
    ja:wizard.mode_local) printf '%s' "このPCでランチャーを起動" ;;
    en:wizard.mode_remote) printf '%s' "Connect to another server" ;;
    ja:wizard.mode_remote) printf '%s' "別のサーバーへ接続" ;;
    en:wizard.yes) printf '%s' "Yes" ;;
    ja:wizard.yes) printf '%s' "はい" ;;
    en:wizard.no) printf '%s' "No" ;;
    ja:wizard.no) printf '%s' "いいえ" ;;
    en:wizard.primary_output_prompt) printf '%s' "Primary display output name (enter auto to detect)" ;;
    ja:wizard.primary_output_prompt) printf '%s' "メイン画面の出力名 (自動検出する場合は auto)" ;;
    en:wizard.internal_display_prompt) printf '%s' "Disable the built-in display?" ;;
    ja:wizard.internal_display_prompt) printf '%s' "PC内蔵ディスプレイを無効にしますか?" ;;
    en:wizard.internal_output_prompt) printf '%s' "Built-in display output name" ;;
    ja:wizard.internal_output_prompt) printf '%s' "内蔵ディスプレイの出力名" ;;
    en:wizard.audio_sink_prompt) printf '%s' "Audio output sink name (enter auto for system default)" ;;
    ja:wizard.audio_sink_prompt) printf '%s' "音声出力シンク名 (システム既定を使う場合は auto)" ;;
    en:wizard.lid_prompt) printf '%s' "Prevent suspend when the laptop lid is closed?" ;;
    ja:wizard.lid_prompt) printf '%s' "ノートPCの蓋を閉じてもサスペンドしないようにしますか?" ;;
    en:wizard.auto) printf '%s' "Auto-detect" ;;
    ja:wizard.auto) printf '%s' "自動検出" ;;
    en:wizard.system_default) printf '%s' "System default" ;;
    ja:wizard.system_default) printf '%s' "システム既定" ;;
    en:wizard.primary_output_summary) printf '  Primary display: %s' "$1" ;;
    ja:wizard.primary_output_summary) printf '  メイン画面: %s' "$1" ;;
    en:wizard.internal_display_summary) printf '  Disable built-in display: %s (output: %s)' "$([[ "$1" == true ]] && printf Yes || printf No)" "$2" ;;
    ja:wizard.internal_display_summary) printf '  内蔵画面を無効化: %s (出力名: %s)' "$([[ "$1" == true ]] && printf はい || printf いいえ)" "$2" ;;
    en:wizard.audio_sink_summary) printf '  Audio output: %s' "$1" ;;
    ja:wizard.audio_sink_summary) printf '  音声出力: %s' "$1" ;;
    en:wizard.lid_summary) printf '  Inhibit lid suspend: %s' "$([[ "$1" == true ]] && printf Yes || printf No)" ;;
    ja:wizard.lid_summary) printf '  蓋閉じ時のサスペンド抑止: %s' "$([[ "$1" == true ]] && printf はい || printf いいえ)" ;;
    en:wizard.mode_prompt) printf '%s' "Launcher mode (local/remote)" ;;
    ja:wizard.mode_prompt) printf '%s' "起動方式 (local/remote)" ;;
    en:wizard.mode_invalid) printf '%s' "Enter local or remote." ;;
    ja:wizard.mode_invalid) printf '%s' "local または remote を入力してください" ;;
    en:wizard.url_prompt) printf '%s' "Launcher URL" ;;
    ja:wizard.url_prompt) printf '%s' "ランチャーの接続URL" ;;
    en:wizard.url_invalid) printf '%s' "Enter a URL starting with http:// or https://." ;;
    ja:wizard.url_invalid) printf '%s' "http:// または https:// から始まるURLを入力してください" ;;
    en:wizard.image_prompt) printf '%s' "Launcher Docker image" ;;
    ja:wizard.image_prompt) printf '%s' "ランチャーのDockerイメージ" ;;
    en:wizard.image_invalid) printf '%s' "Enter a Docker image name without spaces." ;;
    ja:wizard.image_invalid) printf '%s' "空白を含まないDockerイメージ名を入力してください" ;;
    en:wizard.profile_list) printf 'Available remote profiles: %s' "$1" ;;
    ja:wizard.profile_list) printf '利用可能なリモコンプロファイル: %s' "$1" ;;
    en:wizard.profile_prompt) printf '%s' "Remote profile" ;;
    ja:wizard.profile_prompt) printf '%s' "リモコンプロファイル" ;;
    en:wizard.profile_invalid) printf '%s' "Enter a profile name from the list." ;;
    ja:wizard.profile_invalid) printf '%s' "一覧にあるプロファイル名を入力してください" ;;
    en:wizard.no_profiles) printf '%s' "No remote profiles are available." ;;
    ja:wizard.no_profiles) printf '%s' "利用可能なリモコンプロファイルがありません" ;;
    en:wizard.summary) printf '%s' "Configuration summary:" ;;
    ja:wizard.summary) printf '%s' "設定内容:" ;;
    en:wizard.mode_label) printf '%s' "Launcher mode" ;;
    ja:wizard.mode_label) printf '%s' "起動方式" ;;
    en:wizard.url_label) printf '%s' "Launcher URL" ;;
    ja:wizard.url_label) printf '%s' "接続URL" ;;
    en:wizard.image_label) printf '%s' "Docker image" ;;
    ja:wizard.image_label) printf '%s' "Dockerイメージ" ;;
    en:wizard.profile_label) printf '%s' "Remote profile" ;;
    ja:wizard.profile_label) printf '%s' "リモコンプロファイル" ;;
    en:wizard.mode_summary) printf '  Launcher mode: %s' "$1" ;;
    ja:wizard.mode_summary) printf '  起動方式: %s' "$1" ;;
    en:wizard.url_summary) printf '  Launcher URL: %s' "$1" ;;
    ja:wizard.url_summary) printf '  接続URL: %s' "$1" ;;
    en:wizard.image_summary) printf '  Docker image: %s' "$1" ;;
    ja:wizard.image_summary) printf '  Dockerイメージ: %s' "$1" ;;
    en:wizard.profile_summary) printf '  Remote profile: %s' "$1" ;;
    ja:wizard.profile_summary) printf '  リモコンプロファイル: %s' "$1" ;;
    en:wizard.confirm_prompt) printf '%s' "Continue with these settings? [Y/n]: " ;;
    ja:wizard.confirm_prompt) printf '%s' "この設定でセットアップを続行しますか? [Y/n]: " ;;
    en:wizard.confirm_error) printf '%s' "Could not read confirmation." ;;
    ja:wizard.confirm_error) printf '%s' "確認入力を読み取れません" ;;
    en:wizard.confirm_invalid) printf '%s' "Enter y or n." ;;
    ja:wizard.confirm_invalid) printf '%s' "y または n を入力してください" ;;
    en:wizard.cancel) printf '%s' "Setup cancelled." ;;
    ja:wizard.cancel) printf '%s' "セットアップをキャンセルしました" ;;
    en:wizard.read_error) printf 'Could not read input: %s' "$1" ;;
    ja:wizard.read_error) printf '入力を読み取れません: %s' "$1" ;;

    en:network.unknown_argument) printf 'Unknown argument: %s' "$1" ;;
    ja:network.unknown_argument) printf '不明な引数です: %s' "$1" ;;
    en:network.option_value_missing) printf 'Missing value for option: %s' "$1" ;;
    ja:network.option_value_missing) printf 'オプションの値がありません: %s' "$1" ;;
    en:network.nmcli_missing) printf '%s' "NetworkManager (nmcli) is unavailable." ;;
    ja:network.nmcli_missing) printf '%s' "NetworkManager (nmcli) が利用できません" ;;
    en:network.connection_missing) printf '%s' "Could not detect an active network interface or connection." ;;
    ja:network.connection_missing) printf '%s' "アクティブなネット接続または接続名を検出できません" ;;
    en:network.interface_label) printf 'Interface: %s' "$1" ;;
    ja:network.interface_label) printf 'インターフェース: %s' "$1" ;;
    en:network.connection_label) printf 'Connection: %s' "$1" ;;
    ja:network.connection_label) printf '接続名: %s' "$1" ;;
    en:network.address_label) printf 'Address: %s' "$1" ;;
    ja:network.address_label) printf 'アドレス: %s' "$1" ;;
    en:network.gateway_label) printf 'Gateway: %s' "$1" ;;
    ja:network.gateway_label) printf 'ゲートウェイ: %s' "$1" ;;
    en:network.dns_label) printf 'DNS: %s' "$1" ;;
    ja:network.dns_label) printf 'DNS: %s' "$1" ;;
    en:network.apply_prompt) printf '%s' "Apply these network settings? [y/N]: " ;;
    ja:network.apply_prompt) printf '%s' "この設定を適用しますか? [y/N] " ;;
    en:network.confirm_read_error) printf '%s' "Could not read the confirmation." ;;
    ja:network.confirm_read_error) printf '%s' "確認入力を読み取れません" ;;
    en:network.cancelled) printf '%s' "Network changes cancelled." ;;
    ja:network.cancelled) printf '%s' "ネットワーク設定をキャンセルしました" ;;
    en:network.dhcp_restored) printf '%s' "DHCP has been restored." ;;
    ja:network.dhcp_restored) printf '%s' "DHCPへ戻しました" ;;
    en:network.static_applied) printf '%s' "Static IP settings applied." ;;
    ja:network.static_applied) printf '%s' "固定IPを適用しました" ;;
    en:network.invalid_cidr) printf 'Invalid CIDR address: %s' "$1" ;;
    ja:network.invalid_cidr) printf '不正なCIDRです: %s' "$1" ;;
    en:network.apply_failed) printf '%s' "Could not apply the static IP. Restoring the connection profile." ;;
    ja:network.apply_failed) printf '%s' "固定IPの適用に失敗しました。プロファイルを復元します" ;;
    en:network.address_check_failed) printf '%s' "Could not verify the configured IP address." ;;
    ja:network.address_check_failed) printf '%s' "アドレスの適用を確認できません" ;;
    en:network.gateway_unreachable) printf '%s' "Warning: The gateway is unreachable." ;;
    ja:network.gateway_unreachable) printf '%s' "警告: ゲートウェイへ到達できません" ;;
    en:network.invalid_static_settings) printf '%s' "The static IPv4 address, gateway, or DNS settings are invalid." ;;
    ja:network.invalid_static_settings) printf '%s' "固定IPv4アドレス、ゲートウェイ、またはDNS設定が不正です" ;;
    en:network.address_conflict) printf 'The static IP address may already be in use: %s' "$1" ;;
    ja:network.address_conflict) printf '固定IPが既に使用されている可能性があります: %s' "$1" ;;
    en:network.rollback_failed) printf '%s' "Could not restore the previous network profile; manual network recovery may be required." ;;
    ja:network.rollback_failed) printf '%s' "以前のネットワーク設定を復元できませんでした。手動での復旧が必要な場合があります" ;;
    en:network.static_reservation_recommended) printf '%s' "Reserve this address for the host in your router to prevent DHCP conflicts and keep it stable." ;;
    ja:network.static_reservation_recommended) printf '%s' "DHCPとの競合を避けてアドレスを維持するため、ルーターでこのホストのDHCP予約を設定してください。" ;;

    en:remote.display_missing) printf '%s' "No X11 DISPLAY is available. Run this from the kiosk X11 session." ;;
    ja:remote.display_missing) printf '%s' "X11のDISPLAYがありません。キオスクのX11セッションから実行してください" ;;
    en:remote.dependencies_missing) printf '%s' "xev and stdbuf are required. Install them with: sudo apt install x11-utils coreutils" ;;
    ja:remote.dependencies_missing) printf '%s' "キー取得にはxevとstdbufが必要です。sudo apt install x11-utils coreutils を実行してください" ;;
    en:remote.xev_exited) printf '%s' "xev exited before a key could be captured." ;;
    ja:remote.xev_exited) printf '%s' "xevが終了したため、キーを取得できませんでした" ;;
    en:remote.directory_missing) printf 'Remote profile directory not found: %s' "$1" ;;
    ja:remote.directory_missing) printf 'リモコンプロファイルのディレクトリがありません: %s' "$1" ;;
    en:remote.name_prompt) printf '%s' "Profile name" ;;
    ja:remote.name_prompt) printf '%s' "プロファイル名" ;;
    en:remote.name_read_error) printf '%s' "Could not read the profile name." ;;
    ja:remote.name_read_error) printf '%s' "プロファイル名を読み取れません" ;;
    en:remote.name_invalid) printf '%s' "Use a profile name containing only letters, numbers, hyphens, and underscores." ;;
    ja:remote.name_invalid) printf '%s' "プロファイル名は英数字、ハイフン、アンダースコアで指定してください" ;;
    en:remote.overwrite_prompt) printf 'Profile already exists: %s. Overwrite? [y/N] ' "$1" ;;
    ja:remote.overwrite_prompt) printf '%s は既にあります。上書きしますか? [y/N] ' "$1" ;;
    en:remote.overwrite_read_error) printf '%s' "Could not read the overwrite confirmation." ;;
    ja:remote.overwrite_read_error) printf '%s' "上書き確認の入力を読み取れません" ;;
    en:remote.cancelled) printf '%s' "Cancelled." ;;
    ja:remote.cancelled) printf '%s' "キャンセルしました" ;;
    en:remote.instructions) printf '%s' "Press Enter to assign a key, s to skip, or q to finish the remaining actions." ;;
    ja:remote.instructions) printf '%s' "割り当てる操作はEnter、スキップはs、残りを終了する場合はqを入力します。" ;;
    en:remote.focus_instructions) printf '%s' "Focus the key-capture window, then press the remote button to assign." ;;
    ja:remote.focus_instructions) printf '%s' "キー取得ウィンドウにフォーカスして、割り当てたいリモコンボタンを押してください。" ;;
    en:remote.action_prompt) printf '%s (%s) [Enter/s/q]: ' "$1" "$2" ;;
    ja:remote.action_prompt) printf '%s (%s) [Enter/s/q]: ' "$1" "$2" ;;
    en:remote.action_read_error) printf 'Could not read the action selection: %s' "$1" ;;
    ja:remote.action_read_error) printf '操作の入力を読み取れません: %s' "$1" ;;
    en:remote.window_instructions) printf '%s' "Click the key-capture window and press the remote button once." ;;
    ja:remote.window_instructions) printf '%s' "キー取得ウィンドウをクリックし、リモコンのボタンを1回押してください。" ;;
    en:remote.invalid_keysym) printf 'Could not capture a valid keysym: %s' "$1" ;;
    ja:remote.invalid_keysym) printf '有効なkeysymを取得できませんでした: %s' "$1" ;;
    en:remote.captured) printf 'Captured keysym: %s' "$1" ;;
    ja:remote.captured) printf '取得しました: %s' "$1" ;;
    en:remote.input_invalid) printf '%s' "Enter, s, or q." ;;
    ja:remote.input_invalid) printf '%s' "Enter、s、qのいずれかを入力してください" ;;
    en:remote.no_keys) printf '%s' "No keys were assigned; no profile was created." ;;
    ja:remote.no_keys) printf '%s' "キーが割り当てられていないため、プロファイルを作成しません" ;;
    en:remote.created) printf 'Profile created: %s' "$1" ;;
    ja:remote.created) printf 'プロファイルを作成しました: %s' "$1" ;;
    en:remote.action.home) printf '%s' "Go to the launcher's first tab" ;;
    ja:remote.action.home) printf '%s' "ランチャーの先頭タブへ移動" ;;
    en:remote.action.tab_next) printf '%s' "Move to the next tab" ;;
    ja:remote.action.tab_next) printf '%s' "次のタブへ移動" ;;
    en:remote.action.tab_close) printf '%s' "Close the current tab" ;;
    ja:remote.action.tab_close) printf '%s' "現在のタブを閉じる" ;;
    en:remote.action.fullscreen) printf '%s' "Toggle fullscreen" ;;
    ja:remote.action.fullscreen) printf '%s' "全画面表示を切り替え" ;;
    en:remote.action.osk) printf '%s' "Toggle the on-screen keyboard" ;;
    ja:remote.action.osk) printf '%s' "オンスクリーンキーボードを切り替え" ;;
    en:remote.action.back) printf '%s' "Go back in the browser" ;;
    ja:remote.action.back) printf '%s' "ブラウザーで戻る" ;;
    en:remote.action.volume_up) printf '%s' "Increase volume" ;;
    ja:remote.action.volume_up) printf '%s' "音量を上げる" ;;
    en:remote.action.volume_down) printf '%s' "Decrease volume" ;;
    ja:remote.action.volume_down) printf '%s' "音量を下げる" ;;
    en:remote.action.mute) printf '%s' "Toggle mute" ;;
    ja:remote.action.mute) printf '%s' "ミュートを切り替え" ;;

    en:remote_action.unknown) printf 'Unknown remote action: %s' "$1" ;;
    ja:remote_action.unknown) printf '未知のリモコンアクション: %s' "$1" ;;
    en:remote_action.usage) printf '%s' "Expected one remote action name." ;;
    ja:remote_action.usage) printf '%s' "リモコンアクションを1つ指定してください" ;;
    en:remote_action.failed) printf 'Could not execute remote action: %s' "$1" ;;
    ja:remote_action.failed) printf 'リモコン操作を実行できません: %s' "$1" ;;

    en:kiosk.log_write_failed) printf 'Could not write kiosk log: %s' "$1" ;;
    ja:kiosk.log_write_failed) printf 'キオスクログを書き込めません: %s' "$1" ;;
    en:kiosk.config_missing) printf 'Kiosk configuration not found: %s' "$1" ;;
    ja:kiosk.config_missing) printf 'キオスク設定が見つかりません: %s' "$1" ;;
    en:kiosk.waiting) printf '%s waiting for %s' "$1" "$2" ;;
    ja:kiosk.waiting) printf '%s %s の起動を待っています' "$1" "$2" ;;
    en:kiosk.chrome_exited) printf '%s Chrome exited; restarting' "$1" ;;
    ja:kiosk.chrome_exited) printf '%s Chromeが終了しました。再起動します' "$1" ;;

    en:display_audio.xrandr_missing) printf '%s' "Cannot apply display settings: xrandr is unavailable." ;;
    ja:display_audio.xrandr_missing) printf '%s' "ディスプレイ設定を適用できません: xrandrがありません" ;;
    en:display_audio.primary_failed) printf 'Could not set primary display output: %s' "$1" ;;
    ja:display_audio.primary_failed) printf 'メイン画面の出力を設定できません: %s' "$1" ;;
    en:display_audio.internal_missing) printf '%s' "Cannot disable the built-in display: output name is empty." ;;
    ja:display_audio.internal_missing) printf '%s' "内蔵画面を無効にできません: 出力名が空です" ;;
    en:display_audio.internal_failed) printf 'Could not disable built-in display output: %s' "$1" ;;
    ja:display_audio.internal_failed) printf '内蔵画面の出力を無効にできません: %s' "$1" ;;
    en:display_audio.pactl_missing) printf '%s' "Cannot apply audio output: pactl is unavailable." ;;
    ja:display_audio.pactl_missing) printf '%s' "音声出力を適用できません: pactlがありません" ;;
    en:display_audio.sink_failed) printf 'Could not set default audio sink: %s' "$1" ;;
    ja:display_audio.sink_failed) printf '音声出力先を設定できません: %s' "$1" ;;

    en:osk.onboard_missing) printf '%s' "Onboard is unavailable." ;;
    ja:osk.onboard_missing) printf '%s' "Onboardが利用できません" ;;
    en:osk.stop_failed) printf '%s' "Could not stop the on-screen keyboard." ;;
    ja:osk.stop_failed) printf '%s' "オンスクリーンキーボードを停止できません" ;;
    en:osk.pidfile_write_failed) printf 'Could not write the Onboard pid file: %s' "$1" ;;
    ja:osk.pidfile_write_failed) printf 'Onboardのpidファイルを書き込めません: %s' "$1" ;;
    en:osk.start_failed) printf '%s' "Could not start Onboard." ;;
    ja:osk.start_failed) printf '%s' "Onboardを起動できません" ;;
    *) printf 'Missing message: %s' "$key" ;;
  esac
}

tv_kiosk_print() {
  local message
  message=$(tv_kiosk_message "$@")
  printf '%s\n' "$message"
}

tv_kiosk_prompt() {
  tv_kiosk_message "$@"
}
