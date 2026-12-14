# リモコンプロファイル

`*.conf` は `ACTION=KEYSYM` 形式です。

## BOXPUT G10S King

VirtualBoxでは、まず付属のUSB 2.4GHzレシーバーを使います。BluetoothよりゲストOSに渡しやすく、Ubuntuでは汎用USBキーボード／マウスとして動作することが多いです。

1. VirtualBoxの「設定 → USB」でUSBコントローラーを有効にします。USB 2.0/3.0でレシーバーが表示されない場合、VirtualBoxと同じバージョンのExtension Packが必要なことがあります。
2. VMを起動し、「デバイス → USB」からG10Sのレシーバーを選んでUbuntuに接続します。
3. Ubuntuで `sudo apt install -y usbutils x11-utils` を実行し、`lsusb` にレシーバーが表示されることと、空中マウスが動くことを確認します。

## キーの確認

X11セッション上で、次を実行します。

```bash
xev -event keyboard
```

開いたxevウィンドウにフォーカスしてリモコンのボタンを押し、出力の `keysym` を記録します。SSHから起動する場合は、実際のログインユーザー名に置き換えてください。

```bash
KIOSK_USER=test
sudo -u "$KIOSK_USER" -H env DISPLAY=:0 xev -event keyboard
```

左右キーやEnterはランチャー／ブラウザーの標準操作に使える場合があり、プロファイルへの割り当てが必要なのは主にHome、Back、音量などの特殊ボタンです。キーが出力されない場合は、レシーバーがUbuntu側に接続されているか、xevウィンドウにフォーカスがあるかを確認してください。

## プロファイルの追加・適用

確認した `keysym` を `remotes/g10s.conf` に記録します。既知のアクション名は `scripts/remote_actions.sh` を参照してください。実機でkeysymを確認する前に割り当て値を決め打ちしないでください。

```bash
sudo bash ./setup.sh --remote-profile g10s
sudo systemctl restart lightdm
```
