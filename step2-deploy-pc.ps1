# PC 从零部署 —— 管理员 PowerShell
# 读 00-先填这个-服务器地址和密码.env + 01-服务器参数-自动生成勿改.env；自动下载 mihomo、生成配置、装脚本、配防火墙、启动

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Say($m)  { Write-Host "[deploy] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "[warn] $m"   -ForegroundColor Yellow }

if (-not (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Warn '需要管理员权限，请右键“以管理员身份运行”'; exit 1
}

# ---------- 1. 读参数 ----------
function Read-Env($path) {
    $h = @{}
    if (Test-Path $path) {
        Get-Content $path | ForEach-Object {
            if ($_ -match '^\s*#' -or $_ -notmatch '=') { return }
            $k, $v = $_ -split '=', 2
            $h[$k.Trim()] = $v.Trim()
        }
    }
    return $h
}
$envMap = Read-Env (Join-Path $root '00-先填这个-服务器地址和密码.env')
$info = Read-Env (Join-Path $root '01-服务器参数-自动生成勿改.env')
foreach ($k in $info.Keys) { $envMap[$k] = $info[$k] }

$ip = $envMap['SERVER_IP']
if (-not $ip) { Warn '00-先填这个-服务器地址和密码.env 里 SERVER_IP 为空，或缺少 01-服务器参数-自动生成勿改.env'; exit 1 }
$vlessPort = if ($envMap['VLESS_PORT']) { $envMap['VLESS_PORT'] } else { '8443' }
$uuid      = $envMap['UUID']
$pubKey    = $envMap['REALITY_PUBLIC_KEY']
$shortId   = $envMap['SHORT_ID']
$sni       = if ($envMap['SNI']) { $envMap['SNI'] } else { 'www.microsoft.com' }
$mixedPort = if ($envMap['PC_MIXED_PORT']) { $envMap['PC_MIXED_PORT'] } else { '7897' }

if (-not $uuid -or -not $pubKey -or -not $shortId) {
    Warn '缺少 UUID / REALITY_PUBLIC_KEY / SHORT_ID，请先跑服务器脚本并拿回 01-服务器参数-自动生成勿改.env'; exit 1
}
Say "目标服务器: $ip`:$vlessPort"

# ---------- 2. 目录与二进制 ----------
$surf = 'D:\SurfingWin'
foreach ($d in @('bin', 'config', 'config\log', 'scripts')) {
    New-Item -ItemType Directory -Force (Join-Path $surf $d) | Out-Null
}

$clash = Join-Path $surf 'bin\clash-amd64.exe'
if (-not (Test-Path $clash)) {
    Say '下载 mihomo'
    $ver = 'v1.19.16'
    $zip = Join-Path $env:TEMP 'mihomo.zip'
    $url = "https://github.com/MetaCubeX/mihomo/releases/download/$ver/mihomo-windows-amd64-compatible-$ver.zip"
    try {
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 180
        Expand-Archive -Path $zip -DestinationPath (Join-Path $surf 'bin') -Force
        $exe = Get-ChildItem (Join-Path $surf 'bin') -Filter 'mihomo*.exe' | Select-Object -First 1
        if ($exe) { Copy-Item $exe.FullName $clash -Force }
        Remove-Item $zip -Force -ErrorAction SilentlyContinue
        Say "mihomo 就绪: $clash"
    } catch {
        Warn "下载失败：$($_.Exception.Message)"
        Warn "请手动把 mihomo 的 clash-amd64.exe 放到 $clash 后重跑"
        exit 1
    }
}

# ---------- 3. 渲染配置 ----------
Say '生成 config.yaml（机场自动解析）'
$py = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $py) { Warn '需要 Python 3 + pyyaml，请先安装'; exit 1 }
& $py -c "import yaml" 2>$null
if ($LASTEXITCODE -ne 0) { & $py -m pip install --quiet pyyaml }

$outFile = Join-Path $surf 'config\config.yaml'
& $py (Join-Path $root '内部脚本-不用动\build.py') --target pc --out $outFile
if ($LASTEXITCODE -ne 0) { Warn '生成配置失败'; exit 1 }

if ($mixedPort -ne '7897') {
    $text = Get-Content $outFile -Raw
    $text = $text -replace '(?m)^mixed-port: 7897\r?$', "mixed-port: $mixedPort"
    [IO.File]::WriteAllText($outFile, $text, (New-Object Text.UTF8Encoding($false)))
}

# ---------- 4. 脚本与防火墙 ----------
$assetPc = Join-Path $root '附件-程序与开机脚本\pc'
if (Test-Path $assetPc) {
    Say '恢复启动脚本与锁'
    Copy-Item (Join-Path $assetPc 'Surfing.*') (Join-Path $surf 'scripts') -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force 'C:\ClaudeLock' | Out-Null
    Copy-Item (Join-Path $assetPc '*.ps1') 'C:\ClaudeLock' -Force -ErrorAction SilentlyContinue
    Copy-Item (Join-Path $assetPc 'Claude断线保护.exe') 'C:\ClaudeLock' -Force -ErrorAction SilentlyContinue
    Copy-Item (Join-Path $assetPc 'claude-protect-v3.ico') 'C:\ClaudeLock' -Force -ErrorAction SilentlyContinue

    Say '应用 Claude 锁与 IPv6 兜底'
    foreach ($s in @('ClaudeLockFull.ps1', 'IPv6Block.ps1')) {
        $p = Join-Path 'C:\ClaudeLock' $s
        if (Test-Path $p) { try { & $p } catch { Warn "$s : $($_.Exception.Message)" } }
    }
} else {
    Warn '附件-程序与开机脚本\pc 不存在，跳过脚本与防火墙（只写了配置）'
}

# ---------- 5. 启动与验证 ----------
Say '启动 mihomo'
Get-Process clash-amd64 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Start-Process -FilePath $clash -ArgumentList "-d `"$(Join-Path $surf 'config')`"" -WindowStyle Hidden
Start-Sleep -Seconds 8

$got = try { (Invoke-WebRequest -Uri 'https://ip.sb' -TimeoutSec 15 -UseBasicParsing).Content.Trim() } catch { "失败: $($_.Exception.Message)" }
Write-Host "出口 IP: $got"
if ($got -eq $ip) { Say "OK — 出口 $ip" } else { Warn "出口不是 $ip，检查 $surf\config\config.yaml" }

# ---------- 5.5 桌面快捷方式 ----------
Say '生成桌面快捷方式'
$desktop = [Environment]::GetFolderPath('Desktop')
$exePath = 'C:\ClaudeLock\Claude断线保护.exe'
$icoPath = 'C:\ClaudeLock\claude-protect-v3.ico'
if (Test-Path $exePath) {
    try {
        $sh = New-Object -ComObject WScript.Shell
        $lnk = $sh.CreateShortcut((Join-Path $desktop 'Claude断线保护.lnk'))
        $lnk.TargetPath = $exePath
        $lnk.WorkingDirectory = 'C:\ClaudeLock'
        $lnk.Description = 'Claude 网段断线保护（开关）'
        if (Test-Path $icoPath) { $lnk.IconLocation = "$icoPath,0" }
        $lnk.Save()

        $urlFile = Join-Path $desktop '代理面板.url'
        $icoLine = if (Test-Path $icoPath) { "IconFile=$icoPath" + [Environment]::NewLine + 'IconIndex=0' + [Environment]::NewLine } else { '' }
        [IO.File]::WriteAllText($urlFile, ('[InternetShortcut]' + [Environment]::NewLine + 'URL=http://127.0.0.1:9090/ui/' + [Environment]::NewLine + $icoLine), [Text.Encoding]::ASCII)

        Say '已放到桌面：Claude断线保护 / 代理面板（127.0.0.1:9090）'
    } catch { Warn "建快捷方式失败：$($_.Exception.Message)" }
} else {
    Warn '断线保护工具缺失，跳过桌面快捷方式'
}

# ---------- 6. 检查内置 FlClash（手机没有 root 时用） ----------
Say '电脑端用 Surfing for Windows，不需要 FlClash'
Say 'FlClash 只给无 root 手机用，第三步会按需从 GitHub Releases 下载'

Write-Host ''
Say '完成。开机自启：运行 D:\SurfingWin\开机自启.bat'
Say 'Chrome/Edge QUIC 已被 IPv6Block.ps1 关闭，重启浏览器生效'
Write-Host ''
Say '下一步：手机连 USB，跑 03-第三步-部署安卓手机.ps1'
Say '（顺序不要颠倒：安卓那步要用这台电脑的代理去下 App）'

