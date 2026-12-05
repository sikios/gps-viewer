# 移動ログビューア

Garmin の FIT や GPX ファイルを読み込み、移動の軌跡を地図に重ねて表示するブラウザ用ツールです。

- 読み込んだデータはブラウザ内（IndexedDB）にだけ保存され、外部には送信されません。
- 地図は国土地理院（API キー不要）か Google マップ（API キーが必要）を選べます。
- Google Maps の API キーは画面の「設定」から入力し、ブラウザ内（localStorage）にだけ保存されます。リポジトリには含めません。

## 時計の記録を iCloud Drive にコピーする（Windows）

`tools/copy-garmin-fit.bat` と `tools/copy-garmin-fit.ps1` を同じフォルダに置き、時計を USB で接続してから `copy-garmin-fit.bat` をダブルクリックします。

- 時計の `GARMIN\Activity` から、まだコピーしていない FIT だけを `iCloudDrive\移動ログ\年\月` にコピーします。
- 時計の名前や保存先が違う場合は、`copy-garmin-fit.ps1` 冒頭の `DeviceName` と `Dest` を書き換えてください。
