param(
    [switch]$FlClash,
    [switch]$Surfing
)
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$assetDir = Join-Path $root '附件-程序与开机脚本'

function Fetch-Asset {
    param([string]$Repo, [string]$Pattern, [string]$OutName)

    $dest = Join-Path $assetDir $OutName
    if (Test-Path $dest) {
        Write-Host "[local] $OutName 已存在" -ForegroundColor DarkGray
        return $dest
    }

    New-Item -ItemType Directory -Force -Path $assetDir | Out-Null
    $h = @{ 'User-Agent' = 'vps-deploy-fetch'; 'Accept' = 'application/vnd.github+json' }

    Write-Host "[api] 查询 $Repo 最新 release" -ForegroundColor Cyan
    $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers $h -TimeoutSec 40
    $asset = $rel.assets | Where-Object { $_.name -like $Pattern } | Select-Object -First 1
    if (-not $asset) {
        $names = ($rel.assets | ForEach-Object { $_.name }) -join ', '
        throw "在 $Repo 的 $($rel.tag_name) 里找不到匹配 $Pattern 的文件。现有：$names"
    }

    $mb = [math]::Round($asset.size / 1MB, 1)
    Write-Host "[get] $($asset.name) ($mb MB)" -ForegroundColor Cyan
    $oldProgress = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest $asset.browser_download_url -OutFile $dest -TimeoutSec 1200 -UseBasicParsing
    } finally {
        $ProgressPreference = $oldProgress
    }

    if (-not (Test-Path $dest) -or (Get-Item $dest).Length -lt 1MB) {
        throw "下载失败或文件异常：$dest"
    }
    Write-Host "[ok] 已保存 $dest" -ForegroundColor Green
    return $dest
}

if ($FlClash) {
    Fetch-Asset -Repo 'chen08209/FlClash' -Pattern '*arm64-v8a*.apk' -OutName 'FlClash.apk'
}
if ($Surfing) {
    Fetch-Asset -Repo 'GitMetaio/Surfing' -Pattern '*.zip' -OutName 'Surfing.zip'
}
if (-not $FlClash -and -not $Surfing) {
    Write-Host '用法: fetch-assets.ps1 -FlClash | -Surfing'
    exit 1
}
