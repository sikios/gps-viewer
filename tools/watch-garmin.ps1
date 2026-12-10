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
# 結果は画面右下の小さなウィンドウで知らせる（Windows の通知設定や応答不可モードに左右されない）。
# 作業中のアプリからフォーカスを奪わないよう、アクティブにせずに最前面へ出す
Add-Type -ReferencedAssemblies System.Windows.Forms -WarningAction SilentlyContinue -TypeDefinition @'
namespace GpsLog {
  public class Popup : System.Windows.Forms.Form {
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override System.Windows.Forms.CreateParams CreateParams {
      get {
        var p = base.CreateParams;
        p.ExStyle |= 0x00000008 | 0x00000080 | 0x08000000;   // TOPMOST | TOOLWINDOW | NOACTIVATE
        return p;
      }
    }
  }
}
'@
$script:popup = $null
function Notify($title, $text, $kind = 'Info') {
  if ($script:popup) { $script:popup.Close(); $script:popup.Dispose(); $script:popup = $null }
  $accent = @{ Info = [Drawing.Color]::FromArgb(11, 99, 206); Warning = [Drawing.Color]::FromArgb(242, 158, 0); Error = [Drawing.Color]::FromArgb(198, 40, 40) }[$kind]
  $f = New-Object GpsLog.Popup
  $f.FormBorderStyle = 'None'; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'; $f.TopMost = $true
  $f.BackColor = [Drawing.Color]::White; $f.Size = New-Object Drawing.Size(380, 92)
  $bar = New-Object Windows.Forms.Panel; $bar.BackColor = $accent; $bar.Dock = 'Left'; $bar.Width = 6
  $t1 = New-Object Windows.Forms.Label; $t1.Text = $title; $t1.Font = New-Object Drawing.Font('Yu Gothic UI', 11, [Drawing.FontStyle]::Bold)
  $t1.Location = New-Object Drawing.Point(18, 12); $t1.Size = New-Object Drawing.Size(350, 24)
  $t2 = New-Object Windows.Forms.Label; $t2.Text = $text; $t2.Font = New-Object Drawing.Font('Yu Gothic UI', 10)
  $t2.Location = New-Object Drawing.Point(18, 38); $t2.Size = New-Object Drawing.Size(350, 46); $t2.ForeColor = [Drawing.Color]::FromArgb(60, 64, 70)
  $f.Controls.AddRange(@($t2, $t1, $bar))
  # 枠線の代わりに 1px の縁取り
  $f.Add_Paint({ param($s, $e) $e.Graphics.DrawRectangle([Drawing.Pens]::Silver, 0, 0, $s.Width - 1, $s.Height - 1) })
  foreach ($c in @($f, $t1, $t2, $bar)) { $c.Add_Click({ if ($script:popup) { $script:popup.Close() } }); $c.Cursor = 'Hand' }
  $wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
  $x = $wa.Right - $f.Width - 16; $y = $wa.Bottom - $f.Height - 16
  # 表示しておく時間: 失敗は長め
  $timer = New-Object Windows.Forms.Timer; $timer.Interval = $(if ($kind -eq 'Info') { 8000 } else { 30000 })
  $timer.Add_Tick({ $this.Stop(); if ($script:popup) { $script:popup.Close() } })
  $f.Add_FormClosed({ $timer.Dispose() }.GetNewClosure())
  $f.Location = New-Object Drawing.Point($x, $y)
  $f.Show(); $f.Refresh()
  $timer.Start()
  $script:popup = $f
}

# 接続の有無は WMI（デバイス一覧）で調べる。エクスプローラーの「PC」の一覧は、
# 起動しっぱなしのプロセスでは新しく接続した機器が見えないことがあるため使わない
$filter = "Name='{0}'" -f ($DeviceName -replace "'", "''")
function Test-Watch { [bool](Get-CimInstance Win32_PnPEntity -Filter $filter | Where-Object { $_.Status -eq 'OK' }) }

# ログに 1 行書く（ログが書けなくても監視は止めない）
function Write-Log($text) {
  try { Add-Content -Path $log -Encoding UTF8 -Value ("==== {0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text) } catch {}
}

# 起動時に接続済みでも取り込むよう、「未接続」から始める
$present = $false
$next = Get-Date
$lastErr = ''
Write-Log "監視を開始（$DeviceName）"
try {
  while (-not $script:quit) {
    # 1 回分の処理でエラーが起きても（スリープ復帰直後のデバイス確認の失敗など）、記録して監視を続ける
    try {
      [System.Windows.Forms.Application]::DoEvents()
      if ((Get-Date) -ge $next) {
        $next = (Get-Date).AddSeconds($IntervalSec)
        $now = Test-Watch
        $was = $present; $present = $now   # 取り込みが途中で失敗しても、つなぎ直すまでは繰り返さない
        if ($now -and -not $was) {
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
        $lastErr = ''
      }
    } catch {
      # 同じエラーが続くときは最初の 1 回だけ記録する
      $e = "エラー（監視は続けます）: {0}（{1} 行目）" -f $_.Exception.Message, $_.InvocationInfo.ScriptLineNumber
      if ($e -ne $lastErr) { Write-Log $e; $lastErr = $e }
      $next = (Get-Date).AddSeconds($IntervalSec)
    }
    Start-Sleep -Milliseconds 250
  }
  Write-Log '監視を終了（通知領域のメニューから「終了」）'
} catch {
  Write-Log ("監視が止まりました: {0}" -f $_.Exception.Message)
} finally {
  try { $icon.Visible = $false; $icon.Dispose() } catch {}
  try { $mutex.ReleaseMutex() } catch {}
}
