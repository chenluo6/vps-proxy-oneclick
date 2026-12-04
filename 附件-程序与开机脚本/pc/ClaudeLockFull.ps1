$log = Join-Path $env:TEMP 'claude-app-lock.log'
"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') start" | Out-File $log

$paths = New-Object System.Collections.Generic.List[string]

# Store 版：动态取当前安装位置，不写死版本号
$pkg = Get-AppxPackage -Name Claude -ErrorAction SilentlyContinue
if ($pkg -and $pkg.InstallLocation -and (Test-Path $pkg.InstallLocation)) {
  Get-ChildItem $pkg.InstallLocation -Recurse -Filter *.exe -ErrorAction SilentlyContinue |
    ForEach-Object { $paths.Add($_.FullName) }
  "store: $($pkg.PackageFullName)" | Out-File $log -Append
} else {
  "store: not found" | Out-File $log -Append
}

# 只对真实存在的路径建规则
$cands = @(
  (Join-Path $env:USERPROFILE '.local\bin\claude.exe'),
  (Join-Path $env:LOCALAPPDATA 'Programs\claude-code\claude.exe'),
  (Join-Path $env:APPDATA 'npm\claude.cmd'),
  (Join-Path $env:APPDATA 'npm\claude')
)
foreach ($p in $cands) {
  if (Test-Path -LiteralPath $p) {
    $paths.Add($p)
  } else {
    "skip: $p" | Out-File $log -Append
  }
}

"paths: $($paths.Count)" | Out-File $log -Append

# 先清掉旧编号，避免换路径后留下孤儿规则
Get-NetFirewallRule -DisplayName 'KS-Claude-A*' -ErrorAction SilentlyContinue |
  Remove-NetFirewallRule -ErrorAction SilentlyContinue

$i = 100
foreach ($p in ($paths | Sort-Object -Unique)) {
  $i++
  netsh advfirewall firewall add rule name="KS-Claude-A$i" dir=out action=block program="$p" remoteip=160.79.104.0/22 profile=any enable=yes | Out-Null
  "add: KS-Claude-A$i <- $p" | Out-File $log -Append
}
"added: up to A$i" | Out-File $log -Append

Get-NetFirewallRule -DisplayName 'KS-Claude-*' | Measure-Object | ForEach-Object { "total=$($_.Count)" } | Out-File $log -Append
"DONE" | Out-File $log -Append
& "$PSScriptRoot\IPv6Block.ps1"