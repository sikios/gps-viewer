# 時計が USB で接続されたら copy-garmin-fit.ps1 を自動で実行し、結果を Windows の通知で知らせます。
# ログオン時に自動で起動するには autostart-on.bat を一度実行してください（止めるときは autostart-off.bat）。
param(
  [string]$DeviceName = 'Forerunner 265S',
  [int]$IntervalSec = 5
)

# 二重に起動しない
$mutex = New-Object System.Threading.Mutex($false, 'Local\gps-viewer-watch-garmin')
if (-not $mutex.WaitOne(0)) { exit }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$copy = Join-Path $PSScriptRoot 'copy-garmin-fit.ps1'
$logDir = Join-Path $env:LOCALAPPDATA 'gps-viewer'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'copy-garmin-fit.log'

# 通知領域のアイコン（右クリックで「ログを開く」「終了」）
$icon = New-Object System.Windows.Forms.NotifyIcon
$icon.Icon = [System.Drawing.SystemIcons]::Information
$icon.Text = "GPS ログ取り込み: $DeviceName の接続を待っています"
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$script:quit = $false
[void]$menu.Items.Add('ログを開く', $null, { if (Test-Path $log) { Start-Process notepad.exe $log } })
[void]$menu.Items.Add('終了', $null, { $script:quit = $true })
$icon.ContextMenuStrip = $menu
$icon.Visible = $true
# 通知は Windows の標準の通知（通知センターにも残る）。使えなければ通知領域の吹き出しにする
$toastAppId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell1.0\powershell.exe'
try {
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
  $useToast = $true
} catch { $useToast = $false }
function Notify($title, $text, $kind = 'Info') {
  if ($useToast) {
    try {
      $esc = { param($t) [Security.SecurityElement]::Escape([string]$t) }
      $x = New-Object Windows.Data.Xml.Dom.XmlDocument
      $x.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$(& $esc $title)</text><text>$(& $esc $text)</text></binding></visual></toast>")
      [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($toastAppId).Show([Windows.UI.Notifications.ToastNotification]::new($x))
      return
    } catch {}
  }
  $icon.BalloonTipIcon = $kind; $icon.BalloonTipTitle = $title; $icon.BalloonTipText = $text
  $icon.ShowBalloonTip(10000)
}

# 接続の有無は WMI（デバイス一覧）で調べる。エクスプローラーの「PC」の一覧は、
# 起動しっぱなしのプロセスでは新しく接続した機器が見えないことがあるため使わない
$filter = "Name='{0}'" -f ($DeviceName -replace "'", "''")
function Test-Watch { [bool](Get-CimInstance Win32_PnPEntity -Filter $filter | Where-Object { $_.Status -eq 'OK' }) }

# 起動時に接続済みでも取り込むよう、「未接続」から始める
$present = $false
$next = Get-Date
try {
  while (-not $script:quit) {
    [System.Windows.Forms.Application]::DoEvents()
    if ((Get-Date) -ge $next) {
      $next = (Get-Date).AddSeconds($IntervalSec)
      $now = Test-Watch
      if ($now -and -not $present) {
        Start-Sleep -Seconds 3   # 接続直後は中身がまだ見えないことがある
        Notify 'GPS ログ取り込み' "$DeviceName から記録をコピーしています…"
        # 接続直後は時計の中身がまだ読めないことがあるので、見つからなければ少し待って 3 回まで試す
        for ($try = 1; $try -le 3; $try++) {
          $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $copy -DeviceName $DeviceName 2>&1 | Out-String
          if ($out -notmatch '見つかりません') { break }
          Start-Sleep -Seconds 5
        }
        Add-Content -Path $log -Encoding UTF8 -Value ("==== {0}`r`n{1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $out.Trim())
        $sum = ($out -split "`r?`n" | Where-Object { $_ -match '^コピー: 新規' } | Select-Object -Last 1)
        if (-not $sum) {
          $msg = ($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
          Notify 'GPS ログ取り込み: 失敗' "$msg（詳細はログ）" 'Error'
        } elseif ($out -match '送信に失敗' -or $sum -notmatch '失敗 0 件') {
          Notify 'GPS ログ取り込み: 一部失敗' "$sum（詳細はログ）" 'Warning'
        } elseif ($sum -match '新規 0 件') {
          Notify 'GPS ログ取り込み' '新しい記録はありません。'
        } else {
          Notify 'GPS ログ取り込み: 完了' (($sum -replace '^コピー: ', '') + '。GitHub に送信しました。')
        }
      }
      $present = $now
    }
    Start-Sleep -Milliseconds 250
  }
} finally {
  $icon.Visible = $false; $icon.Dispose()
  $mutex.ReleaseMutex()
}
