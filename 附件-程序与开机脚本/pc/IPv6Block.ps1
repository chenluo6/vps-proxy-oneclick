# IPv6 出站兜底 + 关闭 Chrome/Edge 的 QUIC（避免 UDP/443 被 REJECT 后请求失败）
$log = "C:\ClaudeLock\ipv6-block.log"
try {
  Get-NetFirewallRule -DisplayName "Block IPv6 Outbound (public)" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
  New-NetFirewallRule -DisplayName "Block IPv6 Outbound (public)" -Direction Outbound -Action Block -Protocol Any -RemoteAddress 2000::/3,fc00::/7 -Profile Any -Enabled True | Out-Null

  foreach ($p in @("HKLM:\SOFTWARE\Policies\Google\Chrome","HKLM:\SOFTWARE\Policies\Microsoft\Edge")) {
    if (-not (Test-Path $p)) { New-Item -Path $p -Force | Out-Null }
    New-ItemProperty -Path $p -Name "QuicAllowed" -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $p -Name "NetworkPredictionOptions" -Value 2 -PropertyType DWord -Force | Out-Null
  }
  "$(Get-Date -f s) ok (ipv6 block + quic off)" | Out-File $log -Encoding utf8
} catch {
  "$(Get-Date -f s) ERR: $($_.Exception.Message)" | Out-File $log -Encoding utf8
}
