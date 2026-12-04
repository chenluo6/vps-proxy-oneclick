param(
    [string]$Token,
    [string]$Tag = 'v1.0.0',
    [string]$Repo = 'chenluo6/vps-proxy-oneclick',
    [switch]$SkipUpload
)
# 打包整套部署包并上传/替换到 Release
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$name = 'vps-proxy-oneclick-' + $Tag + '.zip'
$tmp = Join-Path $env:TEMP ('pack-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$zip = Join-Path $env:TEMP $name

Write-Host "[1/4] 复制文件（排除 .git 与安装包）"
New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'VPS代理一键部署') | Out-Null
robocopy $root (Join-Path $tmp 'VPS代理一键部署') /E /XD '.git' /XF '*.apk' '*.zip' /NFL /NDL /NJH /NJS /NP | Out-Null

Write-Host "[2/4] 压缩"
Add-Type -AssemblyName System.IO.Compression.FileSystem
Remove-Item $zip -Force -ErrorAction SilentlyContinue
[IO.Compression.ZipFile]::CreateFromDirectory($tmp, $zip, [IO.Compression.CompressionLevel]::Optimal, $false)
$mb = [math]::Round((Get-Item $zip).Length / 1MB, 2)
Write-Host "      $zip ($mb MB)"
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

if ($SkipUpload) { Write-Host '跳过上传'; return }
if (-not $Token) { throw '需要 -Token（GitHub PAT）' }

$h = @{ Authorization = "Bearer $Token"; Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28' }
Write-Host "[3/4] 查 Release $Tag"
$rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/tags/$Tag" -Headers $h -TimeoutSec 40
$existing = $rel.assets | Where-Object { $_.name -eq $name }
if ($existing) {
    Write-Host "      删除旧资产 id=$($existing.id)"
    Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/assets/$($existing.id)" -Method DELETE -Headers $h -TimeoutSec 40 | Out-Null
}

Write-Host "[4/4] 上传"
$out = & curl.exe -sS -X POST -H "Authorization: Bearer $Token" -H 'Accept: application/vnd.github+json' -H 'Content-Type: application/zip' --data-binary "@$zip" "https://uploads.github.com/repos/$Repo/releases/$($rel.id)/assets?name=$name" 2>&1
if ($out -match '"state"') {
    $a = $out | ConvertFrom-Json
    Write-Host "[ok] $($a.name) $([math]::Round($a.size/1KB,0)) KB $($a.state)" -ForegroundColor Green
} else {
    Write-Host "上传返回：$($out -join ' ')" -ForegroundColor Red
}
