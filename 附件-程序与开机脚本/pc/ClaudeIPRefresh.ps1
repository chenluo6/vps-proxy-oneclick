# Claude IP 定期刷新 v2
$ErrorActionPreference = 'Continue'
$log = Join-Path $PSScriptRoot 'ClaudeIPRefresh.log'
function Log($m) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m" | Out-File $log -Append -Encoding UTF8 }
Log "=== start ==="

$domains = @('claude.ai','api.anthropic.com','claude.com','claudeusercontent.com','anthropicusercontent.com','anthropic.com','clau.de','cdn.anthropic.com','downloads.claude.ai','downloads.anthropic.com','mcp.anthropic.com','console.anthropic.com','workbench.anthropic.com')

function Resolve-DoH($name) {
  $out = @()
  foreach ($u in @("https://1.1.1.1/dns-query?name=$name&type=A", "https://8.8.8.8/resolve?name=$name&type=A")) {
    try {
      $r = Invoke-RestMethod -Uri $u -Headers @{ accept = 'application/dns-json' } -TimeoutSec 10
      if ($r.Answer) { $out += ($r.Answer | Where-Object { $_.type -eq 1 } | ForEach-Object { $_.data }) }
    } catch { Log "doh fail: $u" }
  }
  return $out
}

$ips = @()
foreach ($d in $domains) {
  $r = Resolve-DoH $d
  Log "$d -> $($r -join ',')"
  $ips += $r
}
$ips = $ips | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' -and $_ -notmatch '^198\.18\.' -and $_ -notmatch '^(10|127)\.' } | Sort-Object -Unique
if (-not $ips) { Log 'no ips resolved, keep old rules'; exit 0 }
$nets = $ips | ForEach-Object { "$_/32" } | Sort-Object -Unique
Log "ips=$($ips -join ' ')"
Log "nets=$($nets -join ',')"

# 程序清单
$paths = @()
$storeApp = 'C:\Program Files\WindowsApps\Claude_6.28899.6.0_x64__pzs8sxrjxfjjc'
try { $paths += (Get-ChildItem $storeApp -Recurse -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) } catch {}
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
  foreach ($d in ($env:PATH -split ';')) {
    $c = Join-Path $d $n
    if (Test-Path $c) { $paths += $c }
  }
}
$paths = $paths | Sort-Object -Unique
Log "programs=$($paths.Count)"
foreach ($p in $paths) { Log "  prog: $p" }

Get-NetFirewallRule -DisplayName 'KS-Claude-DYN-*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
Get-NetFirewallRule -DisplayName 'KS-Claude-PKGDYN' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue

$remote = $nets -join ','
$i = 200
foreach ($p in $paths) {
  $i++
  netsh advfirewall firewall add rule name="KS-Claude-DYN-$i" dir=out action=block program="$p" remoteip=$remote profile=any enable=yes | Out-Null
}
try { New-NetFirewallRule -DisplayName 'KS-Claude-PKGDYN' -Direction Outbound -Action Block -Package 'Claude_pzs8sxrjxfjjc' -RemoteAddress $nets -Profile Any -ErrorAction SilentlyContinue | Out-Null } catch { Log "pkg rule fail" }
Log "done: rules for $($paths.Count) programs, nets=$($nets.Count)"
# 全局锁：所有程序到 Anthropic 段一律阻断（静态 /21 + 动态解析 /32）
$allNets = @('160.79.104.0/21') + $nets
try {
    Set-NetFirewallRule -DisplayName 'KS-Claude-GLOBAL' -RemoteAddress $allNets -ErrorAction Stop
    Log "global lock updated: $($allNets.Count) ranges"
} catch {
    New-NetFirewallRule -DisplayName 'KS-Claude-GLOBAL' -Direction Outbound -Action Block -RemoteAddress $allNets -Profile Any -ErrorAction SilentlyContinue | Out-Null
    Log "global lock created: $($allNets.Count) ranges"
}
# IPv6 全局锁（静态）
$v6 = '2607:6bc0::/32'
try {
    Set-NetFirewallRule -DisplayName 'KS-Claude-GLOBAL-V6' -RemoteAddress $v6 -ErrorAction Stop
} catch {
    New-NetFirewallRule -DisplayName 'KS-Claude-GLOBAL-V6' -Direction Outbound -Action Block -RemoteAddress $v6 -Profile Any -ErrorAction SilentlyContinue | Out-Null
}
Log "v6 lock ensured: $v6"
# 全局锁已覆盖所有程序，删除按程序生成的冗余规则
Get-NetFirewallRule -DisplayName 'KS-Claude-DYN-*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue  # Remove-RedundantDyn
Get-NetFirewallRule -DisplayName 'KS-Claude-PKGDYN' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue