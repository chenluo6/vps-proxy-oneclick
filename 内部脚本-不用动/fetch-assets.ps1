param(
    [switch]$FlClash,
    [switch]$Surfing
)
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$assetDir = Join-Path $root '附件-程序与开机脚本'

# 预置安装包的镜像仓库（本项目 Release）；没有就回官方源
$MIRROR = 'chenluo6/vps-proxy-oneclick'

function Find-Local {
    param([string]$Pattern)
    $hit = Get-ChildItem $assetDir -File -Filter $Pattern -ErrorAction SilentlyContinue |
        Sort-Object Length -Descending | Select-Object -First 1
    if ($hit) { return $hit.FullName }
    return $null
}

function Invoke-Download {
    param([string]$Url, [string]$Dest)
    $old = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try {
        Invoke-WebRequest $Url -OutFile $Dest -TimeoutSec 1800 -UseBasicParsing
    } finally {
        $ProgressPreference = $old
    }
    if (-not (Test-Path $Dest)) { return $false }
    $mb = [math]::Round((Get-Item $Dest).Length / 1MB, 1)
    if ($mb -lt 1) { return $false }
    Write-Host "[ok] 已保存 $Dest ($mb MB)" -ForegroundColor Green
    return $true
}

function Fetch-Asset {
    param(
        [string]$Name,          # FlClash / Surfing
        [string]$LocalPattern,
        [string]$ApiPattern,
        [string]$OutName,
        [string[]]$Repos,       # 依次尝试
        [string]$StaticRepo,
        [string]$StaticFile
    )

    $dest = Join-Path $assetDir $OutName

    # 1) 本地已有（兼容 Surfing_v7.9.0_release.zip 这种带版本的名字）
    $local = Find-Local -Pattern $LocalPattern
    if ($local) {
        Write-Host ("[local] 用现成的 " + (Split-Path $local -Leaf)) -ForegroundColor DarkGray
        return $local
    }

    New-Item -ItemType Directory -Force -Path $assetDir | Out-Null

    # 2) GitHub API 逐个源查
    $apiHeader = @{ 'User-Agent' = 'vps-deploy-fetch'; 'Accept' = 'application/vnd.github+json' }
    foreach ($repo in $Repos) {
        if (-not $repo) { continue }
        try {
            Write-Host "[api] 查询 $repo" -ForegroundColor Cyan
            $rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers $apiHeader -TimeoutSec 40
            $asset = $rel.assets | Where-Object { $_.name -like $ApiPattern } | Select-Object -First 1
            if (-not $asset) {
                Write-Host "      $($rel.tag_name) 里没有 $ApiPattern，换下一个源" -ForegroundColor DarkYellow
                continue
            }
            Write-Host "[get] $repo -> $($asset.name) ($([math]::Round($asset.size/1MB,1)) MB)" -ForegroundColor Cyan
            if (Invoke-Download -Url $asset.browser_download_url -Dest $dest) { return $dest }
            Remove-Item $dest -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Host "      API 失败：$($_.Exception.Message.Split([char]10)[0])" -ForegroundColor DarkYellow
        }
    }

    # 3) 静态链接兜底（不消耗 API 额度）
    if ($StaticRepo -and $StaticFile) {
        $url = "https://github.com/$StaticRepo/releases/latest/download/$StaticFile"
        Write-Host "[static] $url" -ForegroundColor Cyan
        try {
            if (Invoke-Download -Url $url -Dest $dest) { return $dest }
        } catch {
            Write-Host "      静态链接失败：$($_.Exception.Message.Split([char]10)[0])" -ForegroundColor DarkYellow
        }
        Remove-Item $dest -Force -ErrorAction SilentlyContinue
    }

    throw "没取到 $Name。检查代理，或手动下载后放到 $assetDir 并命名为 $OutName"
}

if ($FlClash) {
    Fetch-Asset -Name 'FlClash' `
        -LocalPattern 'FlClash*.apk' -ApiPattern 'FlClash*.apk' -OutName 'FlClash.apk' `
        -Repos @($MIRROR, 'chen08209/FlClash') `
        -StaticRepo $MIRROR -StaticFile 'FlClash.apk'
}
if ($Surfing) {
    Fetch-Asset -Name 'Surfing' `
        -LocalPattern 'Surfing*.zip' -ApiPattern '*.zip' -OutName 'Surfing.zip' `
        -Repos @($MIRROR, 'GitMetaio/Surfing') `
        -StaticRepo $MIRROR -StaticFile 'Surfing_v7.9.0_release.zip'
}
if (-not $FlClash -and -not $Surfing) {
    Write-Host '用法: fetch-assets.ps1 -FlClash | -Surfing'
    exit 1
}
