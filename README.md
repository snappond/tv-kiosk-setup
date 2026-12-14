# tv-kiosk-setup

Ubuntu Server 24.04 LTS以降のx86_64向けキオスクセットアップです。Ubuntu 24以降はOSバージョン警告を出さずに続行します。SSHサーバーもインストールし、起動時に自動起動するよう設定します。
リモコン操作中にポインターを見つけやすいよう、ChromeではDMZ-Whiteカーソルを48pxで使用します。

## setup.shだけをダウンロードして実行

```bash
curl -fsSL https://raw.githubusercontent.com/snappond/tv-kiosk-setup/v0.0.19/setup.sh -o setup.sh
sudo bash setup.sh
```

実行時に必要なファイル構成が見つからない場合、GitHubから同じリリースのセットアップ一式を `/opt/tv-kiosk-setup/v0.0.19` にダウンロードして再実行します。`curl`、`wget`、または`python3`のいずれかが必要です。

端末から実行すると、ウィザードの冒頭で表示言語を選べます。初期値はOSのロケールに従います。選択した言語は保存され、セットアップのエラー・ネットワーク設定・キオスクログ・リモコン用スクリプトにも反映されます。起動方式とリモコンプロファイルは番号で選択でき、接続URL・ローカル起動時のDockerイメージ・画面出力・内蔵画面・音声出力・蓋閉じ時の動作を順番に設定できます。保存済みの値が初期値として表示されるため、変更しない項目はEnterでそのまま使えます。画面出力と音声出力には `auto` を指定すると自動検出またはシステム既定に戻せます。設定内容は適用前にまとめて確認できます。

```bash
sudo bash setup.sh
```

無人実行または従来どおり既定値で進める場合は `--yes` を指定します。コマンドライン引数で設定した値は対話式の初期値になります。

ローカルランチャーを起動する例:

```bash
sudo ./setup.sh \
  --launcher-mode local \
  --lid-inhibit true \
  --remote-profile default \
  --yes
```

`local`では [GHCR上のtv-carousel-launcher v0.0.8イメージ](https://github.com/snappond/tv-carousel-launcher/pkgs/container/tv-carousel-launcher) をpullし、同梱のCompose設定で起動して `/healthz` の応答を確認します。ランチャーのソース取得やホスト上でのビルドは不要です。
別バージョンを使う場合は`--launcher-image ghcr.io/snappond/tv-carousel-launcher:<tag>`で指定できます。
ローカル運用では、他のテレビ端末やスマートフォンから安定して接続できるよう、セットアップ時に現在のネットワーク設定を引き継いでホストを固定IP化します。ルーターのDHCPプールと競合しないアドレスを使い、可能であればルーター側にもDHCP予約を設定してください。固定IPを適用できなかった場合は警告を表示してセットアップを続けます。`--no-static-ip`は固定IPを解除してDHCPへ戻す場合に使用します。

UFWが有効な環境では、SSH接続に `sudo ufw allow 22/tcp` が必要です。セットアップはファイアウォールを自動変更しません。

別ホストへ接続する例:

```bash
sudo ./setup.sh \
  --launcher-mode remote \
  --launcher-url http://192.168.1.20:8080 \
  --yes
```

再実行しても `~/.config/google-chrome-tv` は削除しません。接続先、ディスプレイ、リモコン設定は指定項目のみ更新できます。

新しいリリースの`setup.sh`で再セットアップすると、既存の設定とDockerボリューム内のデータを引き継いで更新します。新しいセットアップ一式を取得・検証した後、`/opt/tv-kiosk-setup`にある旧バージョンのセットアップファイルだけを削除してから更新します。DockerのDB・設定を削除する通常のアンインストールとは異なります。

## アンインストール

`uninstall.sh`をダウンロードして実行します。実行前に対象ユーザーと削除内容を確認します。

```bash
curl -fsSL https://raw.githubusercontent.com/snappond/tv-kiosk-setup/v0.0.19/uninstall.sh -o uninstall.sh
sudo bash uninstall.sh
```

ローカルランチャーのコンテナを停止・削除し、このセットアップのDockerイメージとComposeボリューム（ランチャーの保存データを含む）も削除します。キオスク用スクリプト、設定、ログ、自動ログイン・蓋閉じ設定も削除します。
Dockerエンジン自体や他のDockerプロジェクトは停止・削除しません。Chromeのユーザーデータ、ネットワーク設定、セットアップで導入したOSパッケージも保持します。Dockerイメージが他のコンテナでも使われている場合は、そのイメージを残します。

無人実行では、内容を確認のうえ`--yes`を指定してください。

```bash
sudo bash uninstall.sh --yes
```
