# 移動ログビューア

Garmin の FIT や GPX ファイルを読み込み、移動の軌跡を地図に重ねて表示するブラウザ用ツールです。

- 読み込んだデータはブラウザ内（IndexedDB）にだけ保存され、外部には送信されません。
- 地図は国土地理院（API キー不要）か Google マップ（API キーが必要）を選べます。
- Google Maps の API キーは画面の「設定」から入力し、ブラウザ内（localStorage）にだけ保存されます。リポジトリには含めません。

## データ用リポジトリと同期する

FIT / GPX を非公開のデータ用リポジトリ（例: `ユーザー名/gps-data`）に置き、ビューアの「設定」でリポジトリ名と読み取り専用トークンを入力すると、起動時と「同期」ボタンで新しい記録だけを取り込みます。トークンはブラウザ内（localStorage）にだけ保存されます。

## 時計の記録をデータ用リポジトリに送る（Windows）

### 初回の準備

1. Git for Windows をインストールする
2. データ用リポジトリを `C:\Users\（ユーザー名）\gps-data` に clone する（初回は GitHub へのログインを求められます）
3. `tools/copy-garmin-fit.bat` と `tools/copy-garmin-fit.ps1` を同じフォルダに置く

### 毎回の操作

時計を USB で接続し、`copy-garmin-fit.bat` をダブルクリックします。時計の `GARMIN\Activity` から、まだ保存していない FIT だけを `gps-data\年\月` にコピーし、GitHub に送ります。

時計の名前や保存先が違う場合は、`copy-garmin-fit.ps1` 冒頭の `DeviceName` と `Dest` を書き換えてください。
