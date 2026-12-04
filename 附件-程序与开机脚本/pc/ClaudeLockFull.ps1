$log = 'C:\Users\tangj\Documents\deepseek-harness\default-workspace\chain2\claude-app-lock.log'
"start" | Out-File $log

$paths = New-Object System.Collections.Generic.List[string]
$storeApp = 'C:\Program Files\WindowsApps\Claude_6.28899.6.0_x64__pzs8sxrjxfjjc'
if (Test-Path $storeApp) {
  Get-ChildItem $storeApp -Recurse -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { $paths.Add($_.FullName) }
}
foreach ($p in @("$env:USERPROFILE\.local\bin\claude.exe","$env:LOCALAPPDATA\Programs\claude-code\claude.exe","$env:APPDATA\npm\claude.cmd","$env:APPDATA\npm\claude")) {
  $paths.Add($p)
}
"paths: $($paths.Count)" | Out-File $log -Append

$i = 100
foreach ($p in ($paths | Sort-Object -Unique)) {
  $i++
  netsh advfirewall firewall delete rule name="KS-Claude-A$i" | Out-Null
  netsh advfirewall firewall add rule name="KS-Claude-A$i" dir=out action=block program="$p" remoteip=160.79.104.0/22 profile=any enable=yes | Out-Null
}
"added: $i" | Out-File $log -Append

Get-NetFirewallRule -DisplayName 'KS-Claude-*' | Measure-Object | ForEach-Object { "total=$($_.Count)" } | Out-File $log -Append
"DONE" | Out-File $log -Append
& "$PSScriptRoot\IPv6Block.ps1"
