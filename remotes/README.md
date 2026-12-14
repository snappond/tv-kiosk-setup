# リモコンプロファイル

`*.conf` は `ACTION=KEYSYM` 形式です。

`ubuntutest.conf` は、Left/Rightをそのまま通し、Up/Downでフォーカス移動、Menuでランチャー先頭へ移動、BackSpaceでブラウザーを戻り、Alt_Lで現在のタブを閉じる設定です。

真ん中ボタンなどで項目を開く場合は、リモコンプロファイルに `ACTION_SELECT=決定キーのkeysym` を追加し、セットアップを再適用してください。例: `ACTION_SELECT=KP_Enter` または `ACTION_SELECT=Return`。`ACTION_SELECT` はブラウザーへ `Enter` を送ります。

リモコン追加の流れ:

1. 対象のUbuntu環境でリモコンを接続する。
2. `xev`でボタンのkeysymを調べる。
3. プロファイル生成スクリプトで操作とkeysymを対応付ける。
4. プロファイルを指定してセットアップを再実行し、適用する。

## プロファイル生成

BOXPUT G10S Kingは、まず付属のUSB 2.4GHzレシーバーで接続する方法を推奨します。仮想マシンではUSBレシーバーをゲストOSへパススルーしてください。Bluetooth接続でも、Ubuntuから入力デバイスとして認識された後のキー確認手順は同じです。

キー確認にはX11のキーイベントを表示する `xev` が必要です。未導入の場合は、次のコマンドでインストールしてください。USBレシーバーの認識確認には `usbutils` も使えます。

```bash
sudo apt install -y x11-utils usbutils
```

キオスクへSSH接続し、画面に自動ログインしているものと同じUbuntuユーザーで次を実行します。SSH端末から実行して構いません。`xev`の小さなウィンドウはキオスクの画面に開き、キー情報はSSH端末に表示されます。

```bash
DISPLAY=:0 xev -event keyboard
```

キオスク画面上の小さなウィンドウをエアマウスなどでクリックしてから、調べたいリモコンボタンを押します。SSH端末に出る `keysym` の名前を控えてください（`keycode`や`0x...`の値ではありません）。確認が終わったらSSH端末で `Ctrl+C` を押して終了します。

次に、スクリプトで操作ごとにkeysymを入力します。空欄はスキップ、`:q`は残りの操作を終了します。生成先は `remotes/<profile>.conf` です。

```bash
cd /opt/tv-kiosk-setup/v0.0.15
sudo bash scripts/generate_remote_profile.sh
```

## プロファイル適用

プロファイル名 `ubuntutest` を指定してセットアップを再実行します。使用できる操作は `scripts/remote_actions.sh` を参照してください。

```bash
sudo bash ./setup.sh --remote-profile ubuntutest
sudo systemctl restart lightdm
```

リポジトリを別の場所に置いた場合は、そのルートディレクトリに移動してコマンドを実行してください。`Can't open display` と表示された場合は、キオスクの画面に自動ログインしているユーザーでSSH接続していることと、X11セッションが起動していることを確認してください。キーイベントが表示されない場合は、USBレシーバーがUbuntuに接続されていることと、`xev`のウィンドウをクリックしてフォーカスしていることを確認してください。
