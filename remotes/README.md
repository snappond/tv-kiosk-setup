# リモコンプロファイル

`*.conf` は `ACTION=KEYSYM` 形式です。

キー確認:

```bash
xev
```

表示された `keysym` を該当キーに設定し、`setup.sh --remote-profile <name>` を再実行します。
