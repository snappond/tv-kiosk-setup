# リモコンプロファイル

`*.conf` は `ACTION=KEYSYM` 形式です。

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

まずX11セッション上の端末で次を実行し、開いた小さなウィンドウをクリックしてからリモコンのボタンを押します。端末に表示される `keysym` の名前を控えてください（`keycode`や`0x...`の値ではありません）。必要なボタンを調べたら `Ctrl+C` で終了します。

```bash
xev -event keyboard
```

次に、スクリプトで操作ごとにkeysymを入力します。空欄はスキップ、`:q`は残りの操作を終了します。生成先は `remotes/<profile>.conf` です。

```bash
cd /opt/tv-kiosk-setup/v0.0.13
sudo bash scripts/generate_remote_profile.sh
```

## プロファイル適用

プロファイル名（例: `g10s`）を指定してセットアップを再実行します。使用できる操作は `scripts/remote_actions.sh` を参照してください。

```bash
sudo bash ./setup.sh --remote-profile g10s
sudo systemctl restart lightdm
```

リポジトリを別の場所に置いた場合は、そのルートディレクトリに移動してコマンドを実行してください。キーイベントが表示されない場合は、USBレシーバーがUbuntuに接続されていることと、`xev`のウィンドウをクリックしてフォーカスしていることを確認してください。
