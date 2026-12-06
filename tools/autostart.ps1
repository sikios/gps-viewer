# watch-garmin.ps1 をログオン時に自動で起動するよう登録します（スタートアップにショートカットを置く）。
# -Remove を付けると登録を解除し、動いている監視も止めます。
param([switch]$Remove)

$startup = [Environment]::GetFolderPath('Startup')
$lnk = Join-Path $startup 'GPS ログ取り込み.lnk'
$watch = Join-Path $PSScriptRoot 'watch-garmin.ps1'
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$argList = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$watch`""

# いま動いている監視を止める
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
  Where-Object { $_.CommandLine -like '*watch-garmin.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

if ($Remove) {
  if (Test-Path $lnk) { Remove-Item $lnk }
  Write-Host '自動取り込みを解除しました。'
  exit
}

$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnk)
$s.TargetPath = $ps
$s.Arguments = $argList
$s.WorkingDirectory = $PSScriptRoot
$s.WindowStyle = 7   # 最小化
$s.Description = '時計を接続したら GPS ログを自動で取り込む'
$s.Save()

Start-Process -FilePath $ps -ArgumentList $argList -WindowStyle Hidden
Write-Host '自動取り込みを登録し、監視を始めました。'
Write-Host '時計を USB で接続すると、記録のコピーと GitHub への送信を自動で行い、結果を通知で知らせます。'
Write-Host "（ログ: $env:LOCALAPPDATA\gps-viewer\copy-garmin-fit.log）"
