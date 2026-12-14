# tv-kiosk-setup

Ubuntu Server 24.04 LTS x86_64向けのキオスクセットアップです。

対話実行:

```bash
sudo ./setup.sh
```

ローカルランチャーを起動する例:

```bash
sudo ./setup.sh \
  --launcher-mode local \
  --lid-inhibit true \
  --remote-profile default \
  --yes
```

`local`では [GHCR上のtv-carousel-launcher v0.0.1イメージ](https://github.com/snappond/tv-carousel-launcher/pkgs/container/tv-carousel-launcher) をpullし、同梱のCompose設定で起動して `/healthz` の応答を確認します。ランチャーのソース取得やホスト上でのビルドは不要です。
別バージョンを使う場合は`--launcher-image ghcr.io/snappond/tv-carousel-launcher:<tag>`で指定できます。

別ホストへ接続する例:

```bash
sudo ./setup.sh \
  --launcher-mode remote \
  --launcher-url http://192.168.1.20:8080 \
  --yes
```

再実行しても `~/.config/google-chrome-tv` は削除しません。接続先、ディスプレイ、リモコン設定は指定項目のみ更新できます。
