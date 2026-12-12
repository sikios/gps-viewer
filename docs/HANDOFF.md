# 引き継ぎメモ

このリポジトリで作業を続けるための、これまでの経緯・構成・残作業のまとめです。
（公開リポジトリなので、API キー・トークン・位置情報・個人情報はここに書かないこと）

## 目的

日々の移動を GPS で記録し、スマホ（iPhone）で地図に重ねて表示する個人用ツール。

## 決定事項と理由

| 項目 | 決定 | 理由・検討の経緯 |
|---|---|---|
| 記録手段 | 手持ちの Garmin Forerunner 265S（アクティビティを手動で開始・終了） | 追加費用なし、GPX/FIT で取り出せる。終日の自動記録は将来の検討事項 |
| 終日記録の候補（未購入） | サンコー「お散歩ロガー2」（国内現行品、約 20 時間、出力形式は未確認） | i-gotU GT-600B は製造元が事業停止・在庫切れ。Columbus V-2000 は条件に合うが個人輸入。ESP32 での自作も可能（手持ちあり） |
| 表示 | 単一ファイルの Web ページ（`index.html`）を GitHub Pages で公開 | iPhone で使うため。ホーム画面に追加して PWA 的に使う |
| 地図 | Google Maps JavaScript API（キーはウェブサイト制限付き）。キー未設定時は国土地理院タイル（Leaflet） | 利用者の希望で Google マップ。地理院はキー不要の予備 |
| データの置き場所 | 非公開リポジトリ（`gps-data`）に FIT を置き、ビューアが GitHub API で直接取得 | 端末ごとの読み込み操作をなくすため。中継サーバーは使わない方針 |
| 不採用 | Strava 連携 | 2026 年の API ポリシー変更で無料可否が不明確、OAuth にクライアントシークレットが必要で中継サーバーが要るため |
| 不採用 | iCloud Drive での手動運用 | GitHub 方式に移行（スクリプトの旧版はこの方式だった） |

## 構成

```
index.html              ビューア本体（FIT パーサーも内蔵、外部依存は CDN の Leaflet と QR 生成のみ）
manifest.webmanifest    ホーム画面追加用
icon-180.png / icon-512.png
tools/copy-garmin-fit.bat  ダブルクリック用ランチャー
tools/copy-garmin-fit.ps1  時計 → gps-data へのコピーと push
tools/watch-garmin.ps1     時計の接続を待ち、つながったら copy-garmin-fit.ps1 を実行して通知
tools/autostart.ps1        watch-garmin.ps1 をログオン時に起動する登録・解除（autostart-on.bat / autostart-off.bat）
docs/HANDOFF.md         このメモ
```

### ビューア（index.html）

- 読み込み: GitHub 同期（主）/ 設定画面の「ファイルを開く」/ ドラッグ&ドロップ。FIT と GPX に対応。設定画面は外側を押すとキャンセル扱いで閉じる（押し始めも外側のときだけ）。
- FIT パーサー: 自前実装。`record`(20) の緯度経度・時刻、`session`(18) の種目・時間・距離を読む。`sub_sport` が屋内系（1, 6, 26, 58）なら「（屋内）」。
  - 時計のアクティビティ名（`session` の 110、なければ `sport`(12) の 3。UTF-8）も読み、標準の名前（`STD_NAMES`: ラン、ウォーク、屋内バイクなど）以外なら表示名に使う（例: 自作の「ドライブ」）。標準の名前なら従来どおり種目番号から「ランニング」などにする。表示名は取り込み時に決まるので、規則を変えたら取り込み済みの記録は読み直しが必要。
- 記録の選択: 一覧の行か地図上の線を押すと、その線を太く・不透明にして最前面に出し、ほかの線を薄くする（`trackLook` の sel / dim、各エンジンの `look()`）。同じ行をもう一度押すか、地図の何もない所を押すと解除。
- 位置情報のない記録は取り込まない。保存時に約 3 m 未満の点を間引く。
- 保存先（端末ごと）:
  - IndexedDB `gpslog` v2: `acts`（記録）、`synced`（同期済みのパスと sha）
  - localStorage: `engine`（google / gsi、未設定なら google。キーがなければ黙って地理院）、`gmkey`、`ghrepo`、`ghtoken`、`ghexp`（トークンの有効期限、利用者が入力）、`base:<engine>`、`colorBy`（day / sport）、`sportColors`（種目→色）、`lineOpacity`（線の不透明度 0.2〜1）、`hideSports`（種目チップで消した種目の配列）
- GitHub 同期: `GET /repos/{repo}/git/trees/HEAD?recursive=1` で一覧を取り、`synced` にないか sha が変わった `.fit/.gpx` だけを `git/blobs/{sha}`（`Accept: application/vnd.github.raw`）で取得。同時 4 件。起動時・「同期」ボタン・アプリ復帰時（1 分に 1 回まで）に実行。
- 設定用リンク: `#key=...&ghrepo=...&ghtoken=...&ghexp=...`。開くと localStorage に保存し、アドレスバーから消す。設定画面の「他の端末に設定を送る」で QR とリンクを表示。入力欄にリンクを貼るとまとめて読み取る。
- iPhone の注意: ホーム画面アプリと Safari は保存領域が別。QR は Safari で開くので、ホーム画面アプリにはリンクを貼り付けて設定する。

### PC 用スクリプト（tools/copy-garmin-fit.ps1）

- 「PC」配下の時計（既定名 `Forerunner 265S`）を Shell.Application（MTP）でたどり、`Internal Storage\GARMIN\Activity` の `YYYY-MM-DD-hh-mm-ss.fit` を `%USERPROFILE%\gps-data\YYYY\MM\` にコピー（既存はスキップ）。
- コピーがあれば commit して `git push -u origin HEAD`。コミット作成者が未設定なら `<owner>@users.noreply.github.com` を設定。
- 前提: Git for Windows、`gps-data` を `%USERPROFILE%\gps-data` に clone 済み。

### 自動取り込み（tools/watch-garmin.ps1）

- 常駐して 5 秒ごとに WMI（`Win32_PnPEntity` の名前と状態）で時計があるか調べ（エクスプローラーの「PC」の一覧は、常駐プロセスでは後からつないだ機器が見えないことがあった）、未接続 → 接続に変わったら（ログオン時に接続済みでも）`copy-garmin-fit.ps1` を別プロセスで実行し、結果を画面右下の小さなウィンドウで出す（フォーカスを奪わない、成功は 8 秒・失敗は 30 秒で消える、クリックで閉じる）。Windows の通知は、この PC では PowerShell からのものが表示されなかったため使っていない。出力は `%LOCALAPPDATA%\gps-viewer\copy-garmin-fit.log` に追記。
- 通知領域のアイコンを右クリックで「ログを開く」「終了」。名前付きミューテックスで二重起動しない。
- 1 回分の処理ごとに例外を受け止め、ログに「エラー（監視は続けます）」と残して監視を続ける（同じエラーは最初の 1 回だけ記録）。監視の開始と終了もログに残す。2026-12-10 に、それ以前の版がスリープ復帰のころに理由不明で止まっていたため。
- `autostart-on.bat` でスタートアップにショートカットを置いて起動、`autostart-off.bat` で解除して停止。タスクスケジューラーは使っていない（管理者権限が要らないように）。
- 2026-12-06: 時計なしで、ローカルディスクを時計の代わりにして検知 → 実行 → ログ → 二重起動防止を確認。実機の時計での自動取り込みと、自動起動の登録は未確認。

### 時計の中身（2026-12-06 に MTP で確認）

- ファイルがあるのは `GARMIN\Activity`（アクティビティの FIT）と設定類（`Settings.fit`, `Totals.fit`, `Records.fit`, `Sports\*.fit` など）。
- 終日データ用の `Monitor`・`Sleep`・`Metrics`・`HRVStatus`・`SlpDisr`・`SUMMARY` は空。Shell.Application では `Monitor` などに名前のない項目が見えるが、実体はない（フォルダごとコピーしても空）。
- 推測: スマホの Garmin Connect に Bluetooth で同期した時点で、時計から消えている。未検証。
- このため、Monitor / Sleep の取り込みは見送った。必要になったら Garmin Connect 側からの取り出しを検討する。

## 現在の状況

- 済み: ビューア公開、Google マップ表示、端末内保存、設定用リンク / QR、GitHub 同期の実装、データ用リポジトリ作成、読み取り専用トークン作成、`gps-data` の clone。
- 動作確認済み:
  - ビューアの各機能（ヘッドレスブラウザ、GitHub API はモック）、PC と iPhone での Google マップ表示。
  - 2026-12-06: Windows 11 上で PC 用スクリプトを初回実行（修正なしで成功）。時計から FIT 22 件をコピーし、`gps-data` に commit・push。ビューアの「同期」で本物の GitHub API から取り込めた。
- 日々の運用: 時計を接続して `copy-garmin-fit.bat` を実行し、ビューアで「同期」（起動時・復帰時にも自動で同期）。`autostart-on.bat` を登録すれば、時計の接続だけでコピーと push まで行う。
- 次の作業: Google Cloud 側のキー制限と割り当ての確認（下記）。

## 残作業・改善候補

- [x] スクリプトの実行確認とエラー対応（2026-12-06、エラーなし）
- [ ] Google Cloud でキーの制限（ウェブサイト: `https://sikios.github.io/gps-viewer/*`、API: Maps JavaScript API のみ）が正しいか確認
- [ ] Maps JavaScript API の 1 日あたり読み込み回数の上限（割り当て）を設定
- [ ] GitHub トークンの有効期限が来たら再発行し、各端末に設定し直す（設定に有効期限を入れておくと 7 日前からビューアに表示。GitHub API の期限ヘッダーは CORS で読めないため手入力）
- [ ] 日付・期間での絞り込み
- [x] 種目での絞り込み（種目チップ。「すべて」が既定、押すと切り替え、長押しでその種目だけ。地図・一覧・集計に反映。スマホは地図の下端、PC は一覧の上）
- [ ] ヒートマップ表示
- [ ] Garmin の一括エクスポート（ZIP 内の FIT）の取り込み
- [ ] 終日記録用ロガーを導入した場合、その出力形式への対応

## 開発メモ

- テストは Playwright で、CDN（Leaflet, qrcode-generator）をローカルのファイルに差し替え、地図タイルと Google / GitHub への通信はモックした。
- 日時は端末のローカル時刻で表示（日本時間の端末では FIT のファイル名と一致する）。
- 幅 760px 以下（スマホ）: 地図を画面上端（ステータスバーの下）まで広げ、その下に一覧。地図の種類・全体表示・同期・設定は丸いアイコンにして地図の右下に縦に並べ（`.tools`。PC では `display:contents` で従来の文字ボタン）、種目チップと 1 行の集計は左下に重ねる（どちらも Google のロゴと規約の行の上）。ページの高さは `100dvh`（ホーム画面アプリで下に帯が出るのを防ぐ）。上端は iOS のぼかしがかかるので避けた。全体表示はボタンの高さぶん下の余白を足す。Google マップの視点ボタンはスマホでは出さない。件数・距離・時間（`.sum`）もスマホでは JS で header に移し、ボタンの上にすりガラス風（半透明 + backdrop-filter）で重ねる。見出しは隠す。iOS 26 は上端をページの背景色でぼかすため、背景は暗い色にしている。設定画面は下から出るシートにして、色や透明度の変化を地図で見られるようにした。ステータスバーは `black-translucent`（ホーム画面アプリは追加し直さないと反映されないことがある）。
- 線の色は設定で日付ごと・種目ごとを切り替え（種目ごとの色は 8 色から選べる）。パレットは地図の公園・森に紛れないよう緑系を含めない（明るめの赤・青・オレンジ・紫・空色・ピンク・黄・ラベンダー）。旧パレットで保存された種目の色は `OLD_COLOR` で新しい色に読み替える。透明度も設定できる（地図上の線だけ、スタート・ゴールの点は不透明のまま）。設定画面を開いているあいだは、未保存の値（`pv`）で地図を描き直して見せ、キャンセルで元に戻す。
- IndexedDB の版を上げると、古い版のページを開いたままのタブがあるあいだ新しいページは待たされる（2026-12-06 に、これで地図が出なくなった）。いまは `onblocked` で案内を出して先に進み、`onversionchange` で古い側が接続を手放す。版を上げるときもこの仕組みは残すこと。
