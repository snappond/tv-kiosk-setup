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

別ホストへ接続する例:

```bash
sudo ./setup.sh \
  --launcher-mode remote \
  --launcher-url http://192.168.1.20:8080 \
  --yes
```

再実行しても `~/.config/google-chrome-tv` は削除しません。接続先、ディスプレイ、リモコン設定は指定項目のみ更新できます。
