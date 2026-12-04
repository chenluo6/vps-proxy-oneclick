param(
    [switch]$FlClash,
    [switch]$Surfing,
    [switch]$SurfingWin
)
$ErrorActionPreference = 'Stop'

$root = Split-Path $PSScriptRoot -Parent
$assetDir = Join-Path $root '附件-程序与开机脚本'

# 官方仓库（FlClash 已从 chen08209 迁到 concord-net，旧地址会 301）
$REPO_FLCLASH = 'concord-net/FlClash'
$REPO_SURFING = 'GitMetaio/Surfing'
# PC 端用的 Windows 版，仓库和模块是分开的
$REPO_SURFWIN = 'GitMetaio/SurfingWin'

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
    Write-Host ("[ok] 已保存 " + $Dest + " ($mb MB)") -ForegroundColor Green
    return $true
}

# 跟随 /releases/latest 的重定向，拿真实 tag
function Get-LatestTag {
    param([string]$Repo)
    $url = "https://github.com/$Repo/releases/latest"
    $req = [System.Net.WebRequest]::Create($url)
    $req.AllowAutoRedirect = $false
    $req.Timeout = 30000
    $req.UserAgent = 'vps-deploy-fetch'
    try {
        $resp = $req.GetResponse()
        $loc = $resp.Headers['Location']
        $resp.Close()
        if ($loc -and $loc -match '/tag/([^/?#]+)') { return $Matches[1] }
        return $null
    } catch {
        return $null
    }
}

# expanded_assets 是 GitHub 自己的资产列表片段，不消耗 REST API 额度
function Get-AssetUrlFromHtml {
    param([string]$Repo, [string]$Pattern)
    $tag = Get-LatestTag -Repo $Repo
    if (-not $tag) {
        Write-Host '      拿不到最新 tag' -ForegroundColor DarkYellow
        return $null
    }
    $url = "https://github.com/$Repo/releases/expanded_assets/$tag"
    $html = (Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 60).Content
    $seen = @()
    foreach ($m in [regex]::Matches($html, 'href="(/[^"]+/releases/download/[^"]+)"')) {
        $href = $m.Groups[1].Value
        if ($seen -contains $href) { continue }
        $seen += $href
        $file = ($href -split '/')[-1]
        if ($file -like $Pattern) {
            Write-Host ("      tag=" + $tag + " 命中 " + $file) -ForegroundColor DarkGray
            return "https://github.com$href"
        }
    }
    if ($seen.Count) {
        Write-Host ("      tag=" + $tag + " 有 " + $seen.Count + " 个资产，没匹配 " + $Pattern) -ForegroundColor DarkYellow
    }
    return $null
}

function Fetch-Asset {
    param(
        [string]$Name,
        [string]$LocalPattern,
        [string]$ApiPattern,
        [string]$HtmlPattern,
        [string]$OutName,
        [string[]]$Repos
    )

    $dest = Join-Path $assetDir $OutName

    $local = Find-Local -Pattern $LocalPattern
    if ($local) {
        Write-Host ("[local] 用现成的 " + (Split-Path $local -Leaf)) -ForegroundColor DarkGray
        return $local
    }

    New-Item -ItemType Directory -Force -Path $assetDir | Out-Null

    # 2) REST API
    $apiHeader = @{ 'User-Agent' = 'vps-deploy-fetch'; 'Accept' = 'application/vnd.github+json' }
    foreach ($repo in $Repos) {
        try {
            Write-Host "[api] 查询 $repo" -ForegroundColor Cyan
            $rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers $apiHeader -TimeoutSec 40
            $asset = $rel.assets | Where-Object { $_.name -like $ApiPattern } | Select-Object -First 1
            if (-not $asset) {
                Write-Host ("      " + $rel.tag_name + " 里没有 " + $ApiPattern) -ForegroundColor DarkYellow
                continue
            }
            Write-Host ("[get] " + $repo + " -> " + $asset.name + " (" + [math]::Round($asset.size/1MB,1) + " MB)") -ForegroundColor Cyan
            if (Invoke-Download -Url $asset.browser_download_url -Dest $dest) { return $dest }
            Remove-Item $dest -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Host ("      API 失败：" + $_.Exception.Message.Split([char]10)[0]) -ForegroundColor DarkYellow
        }
    }

    # 3) 页面解析兜底
    foreach ($repo in $Repos) {
        try {
            Write-Host "[html] 解析 $repo" -ForegroundColor Cyan
            $url = Get-AssetUrlFromHtml -Repo $repo -Pattern $HtmlPattern
            if (-not $url) { continue }
            Write-Host "[get] $url" -ForegroundColor Cyan
            if (Invoke-Download -Url $url -Dest $dest) { return $dest }
            Remove-Item $dest -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Host ("      页面解析失败：" + $_.Exception.Message.Split([char]10)[0]) -ForegroundColor DarkYellow
        }
    }

    throw "没取到 $Name。检查代理，或手动下载后放进 $assetDir 并命名为 $OutName"
}

if ($FlClash) {
    Fetch-Asset -Name 'FlClash' `
        -LocalPattern 'FlClash*.apk' -ApiPattern '*android-arm64.apk' -HtmlPattern '*android-arm64.apk' `
        -OutName 'FlClash.apk' -Repos @($REPO_FLCLASH)
}
if ($Surfing) {
    Fetch-Asset -Name 'Surfing' `
        -LocalPattern 'Surfing*.zip' -ApiPattern '*.zip' -HtmlPattern '*.zip' `
        -OutName 'Surfing.zip' -Repos @($REPO_SURFING)
}
if ($SurfingWin) {
    Fetch-Asset -Name 'SurfingWin' `
        -LocalPattern 'Surfing_windows*.zip' -ApiPattern '*windows-amd64*.zip' -HtmlPattern '*windows-amd64*.zip' `
        -OutName 'SurfingWin.zip' -Repos @($REPO_SURFWIN)
}
if (-not $FlClash -and -not $Surfing -and -not $SurfingWin) {
    Write-Host '用法: fetch-assets.ps1 -FlClash | -Surfing | -SurfingWin'
    exit 1
}
