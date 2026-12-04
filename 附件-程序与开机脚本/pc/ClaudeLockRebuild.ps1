# Claude 专用锁 重建（静态 /21 兜底）
$ErrorActionPreference = 'Continue'
$log = Join-Path $PSScriptRoot 'ClaudeLockRebuild.log'
function Log($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m" | Out-File $log -Append -Encoding UTF8 }
$range = '160.79.104.0/21'
Log "=== rebuild range=$range ==="

Get-NetFirewallRule -DisplayName 'KS-Claude-*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue

$paths = @()
try { $paths += (Get-ChildItem 'C:\Program Files\WindowsApps\Claude_6.28899.6.0_x64__pzs8sxrjxfjjc' -Recurse -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) } catch {}
$fixed = @(
  "$env:PROGRAMFILES\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:PROGRAMFILES\Microsoft\Edge\Application\msedge.exe",
  "$env:PROGRAMFILES\nodejs\node.exe",
  "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe",
  "$env:WINDIR\system32\curl.exe",
  "$env:WINDIR\system32\cmd.exe",
  "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe",
  "$env:USERPROFILE\.local\bin\claude.exe",
  "$env:LOCALAPPDATA\Programs\claude-code\claude.exe"
)
foreach ($f in $fixed) { if (Test-Path $f) { $paths += $f } }
foreach ($n in @('node.exe','python.exe','python3.exe','pwsh.exe')) {
  foreach ($d in ($env:PATH -split ';')) { $c = Join-Path $d $n; if (Test-Path $c) { $paths += $c } }
}
try { $paths += (Get-ChildItem "$env:APPDATA\npm" -Filter 'claude*' -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName }) } catch {}
try { $paths += (Get-ChildItem "$env:USERPROFILE\.claude\downloads" -Filter 'claude*.exe' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) } catch {}
$paths = $paths | Sort-Object -Unique
$i = 0
foreach ($p in $paths) {
  $i++
  netsh advfirewall firewall add rule name="KS-Claude-$i" dir=out action=block program="$p" remoteip=$range profile=any enable=yes | Out-Null
}
New-NetFirewallRule -DisplayName 'KS-Claude-PKG' -Direction Outbound -Action Block -Package 'Claude_pzs8sxrjxfjjc' -RemoteAddress $range -Profile Any -ErrorAction SilentlyContinue | Out-Null
Log "programs=$i"
Log ("rules=" + ((Get-NetFirewallRule -DisplayName 'KS-Claude-*' | Measure-Object).Count))