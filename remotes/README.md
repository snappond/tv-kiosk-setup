# リモコンプロファイル

`*.conf` は `ACTION=KEYSYM` 形式です。

リモコン追加の流れ:

1. 対象のUbuntu環境で、リモコンのボタンが送るキーを特定する。
2. プロファイル生成スクリプトで `remotes/<profile>.conf` を作る。
3. プロファイルを指定してセットアップを再実行し、適用する。

## キーの特定

BOXPUT G10S Kingは、まず付属のUSB 2.4GHzレシーバーで接続する方法を推奨します。仮想マシンではUSBレシーバーをゲストOSへパススルーしてください。Bluetooth接続でも、Ubuntuから入力デバイスとして認識された後のキー確認手順は同じです。

Ubuntuで `usbutils` と `x11-utils` を入れ、必要なら `lsusb` でUSBレシーバーを確認します。X11セッション上で `xev` を起動し、ウィンドウにフォーカスしてボタンを押します。出力の `keysym` をボタンごとに控えてください。

```bash
sudo apt install -y usbutils x11-utils
lsusb
xev -event keyboard
```

SSHから起動する場合は、`test` をキオスクのログインユーザー名に置き換えます。xevウィンドウが表示されたら、ボタン入力を受け取れるようフォーカスしてください。

```bash
sudo -u test -H env DISPLAY=:0 xev -event keyboard
```

左右キーやEnterはランチャー／ブラウザーの標準操作に使える場合があり、プロファイルへの割り当てが必要なのは主にHome、Back、音量などの特殊ボタンです。キーが出力されない場合は、レシーバーがUbuntu側に接続されているか、xevウィンドウにフォーカスがあるかを確認してください。

## プロファイル生成・適用

生成スクリプトを起動し、プロファイル名（例: `g10s`）と各アクションの `keysym` を入力します。空欄にしたアクションは割り当てを省略します。生成先は `remotes/<profile>.conf` です。使用できるアクション名は `scripts/remote_actions.sh` を参照してください。

```bash
cd /opt/tv-kiosk-setup/v0.0.6
sudo bash scripts/generate_remote_profile.sh
sudo bash ./setup.sh --remote-profile g10s
sudo systemctl restart lightdm
```

リポジトリを別の場所に置いた場合は、そのルートディレクトリに移動して同じコマンドを実行してください。

キーを特定する前に割り当て値を決め打ちしないでください。`xev` が出力するkeysymは接続方式や機器設定によって異なる場合があります。
