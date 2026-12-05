# 時計の GARMIN\Activity から、まだ保存していない FIT をデータ用リポジトリにコピーし、GitHub に送ります。
# 使い方: 時計を USB で接続し、copy-garmin-fit.bat をダブルクリック
param(
  [string]$DeviceName = 'Forerunner 265S',
  [string]$Dest = (Join-Path $env:USERPROFILE 'gps-data')
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path (Join-Path $Dest '.git'))) {
  Write-Host "保存先 $Dest がデータ用リポジトリ（git clone したフォルダ）ではありません。"
  Write-Host "README の「初回の準備」を確認してください。"
  exit 1
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  Write-Host "git が見つかりません。Git for Windows をインストールしてください。"
  exit 1
}

# Git の警告（標準エラー出力）で止まらないよう、ここからはエラーで中断しない
$ErrorActionPreference = 'Continue'

# 先に GitHub 側の最新を取り込んでおく（他の PC から送った場合に備えて）。空のリポジトリでは何もしない
git -C $Dest rev-parse --verify -q HEAD | Out-Null
if ($LASTEXITCODE -eq 0) { git -C $Dest pull --quiet --ff-only }

$shell = New-Object -ComObject Shell.Application
$pc = $shell.NameSpace(17)   # 「PC」
$dev = $pc.Items() | Where-Object { $_.Name -eq $DeviceName } | Select-Object -First 1
if (-not $dev) {
  Write-Host "時計（$DeviceName）が見つかりません。USB で接続されているか確認してください。"
  exit 1
}

# 時計の中を Internal Storage → GARMIN → Activity とたどる
$cur = $dev
foreach ($name in 'Internal Storage', 'GARMIN', 'Activity') {
  $items = @($cur.GetFolder.Items())
  $next = $items | Where-Object { $_.Name -eq $name } | Select-Object -First 1
  # 「Internal Storage」の表示名が言語設定で違う場合は、最初のストレージを使う
  if (-not $next -and $name -eq 'Internal Storage' -and $items.Count -eq 1) { $next = $items[0] }
  if (-not $next) { Write-Host "時計の中に「$name」フォルダが見つかりません。"; exit 1 }
  $cur = $next
}

$copied = 0; $skipped = 0; $failed = 0
foreach ($it in @($cur.GetFolder.Items())) {
  $base = $it.Name -replace '\.fit$', ''
  if ($base -notmatch '^(\d{4})-(\d{2})-\d{2}-\d{2}-\d{2}-\d{2}$') { continue }
  $dir = Join-Path $Dest ("{0}\{1}" -f $Matches[1], $Matches[2])
  $target = Join-Path $dir "$base.fit"
  if (Test-Path $target) { $skipped++; continue }

  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $shell.NameSpace($dir).CopyHere($it, 4 + 16)   # 進行状況を出さず、確認もしない

  # 時計からのコピーは非同期なので、ファイルができてサイズが落ち着くまで待つ
  $waited = 0
  while (-not (Test-Path $target) -and $waited -lt 600) { Start-Sleep -Milliseconds 200; $waited++ }
  if (Test-Path $target) {
    do { $s1 = (Get-Item $target).Length; Start-Sleep -Milliseconds 400; $s2 = (Get-Item $target).Length } while ($s1 -ne $s2)
    Write-Host "コピー: $base.fit"
    $copied++
  } else {
    Write-Host "失敗: $base.fit"
    $failed++
  }
}

Write-Host ""
Write-Host "コピー: 新規 $copied 件 / 保存済み $skipped 件 / 失敗 $failed 件"

if ($copied -gt 0) {
  # コミットの作成者が未設定なら、GitHub の匿名アドレスを使う
  if (-not (git -C $Dest config user.email)) {
    $owner = ((git -C $Dest remote get-url origin) -replace '\.git$', '' -split '[/:]')[-2]
    git -C $Dest config user.name $owner
    git -C $Dest config user.email "$owner@users.noreply.github.com"
  }
  git -C $Dest add -A
  git -C $Dest commit --quiet -m ("{0} 件の記録を追加" -f $copied)
  git -C $Dest push --quiet -u origin HEAD
  if ($LASTEXITCODE -eq 0) { Write-Host "GitHub に送信しました。" } else { Write-Host "GitHub への送信に失敗しました。ネット接続とログイン状態を確認してください。" }
}
