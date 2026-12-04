# 安卓部署 —— PC 上执行，需要 adb
#  有 root  -> Surfing 模块（TPROXY，全局透明，推荐）
#  无 root  -> FlClash（VpnService，配置导入即用）
# 脚本会自动检测 root 并选择路径；也可以用 -Mode surfing / flclash 强制指定

param(
    [ValidateSet('auto', 'surfing', 'flclash')]
    [string]$Mode = 'auto'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Say($m)  { Write-Host "[deploy] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "[warn] $m"   -ForegroundColor Yellow }
function Info($m) { Write-Host "[info] $m"   -ForegroundColor Cyan }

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
if (-not $ip) { Warn '缺少 SERVER_IP（00-先填这个 或 01-服务器参数）'; exit 1 }
if (-not $envMap['UUID'] -or -not $envMap['REALITY_PUBLIC_KEY']) {
    Warn '缺少 UUID / REALITY_PUBLIC_KEY，请先完成第一步'; exit 1
}

# ---------- 设备 ----------
$dev = (adb devices | Select-String -Pattern '\sdevice$' | ForEach-Object { ($_ -split '\s+')[0] })
if (-not $dev) { Warn '没有 adb 设备（需要开 USB 调试并授权）'; exit 1 }
Say "设备: $dev"

$hasRoot = ((adb -s $dev shell 'su -c "id -u"' 2>&1) -match '^\s*0\s*$')
if ($Mode -eq 'auto') {
    if ($hasRoot) { $Mode = 'surfing' } else { $Mode = 'flclash' }
}
if ($Mode -eq 'surfing' -and -not $hasRoot) {
    Warn '强制要走 Surfing 但设备没有 root，改走 FlClash'
    $Mode = 'flclash'
}
Say "模式: $(if ($Mode -eq 'surfing') { 'Surfing 模块（有 root，TPROXY）' } else { 'FlClash（无 root，VpnService）' })"

# ---------- 前置：这台电脑的代理是否就绪 ----------
# 手机有 root 时要重启内核、无 root 时用内置 APK，都不需要联网；
# 这里只是确认电脑端已经跑过第二步
$pcExit = try { (Invoke-WebRequest -Uri 'https://ip.sb' -TimeoutSec 10 -UseBasicParsing).Content.Trim() } catch { '' }
if ($pcExit -eq $ip) {
    Say "电脑代理正常（出口 $pcExit），下面需要联网的部分没问题"
} else {
    Warn "电脑出口是「$pcExit」，不是 $ip"
    Warn '建议先跑 02-第二步-部署这台电脑.ps1（虽然安卓这步已不依赖联网）'
    if ($Mode -eq 'flclash') {
        Say 'FlClash 会在安装那一步从 GitHub Releases 下载（需要代理可用）'
    }
}

# ---------- 配置生成 ----------
$py = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $py) { Warn '需要 Python 3 + pyyaml'; exit 1 }
& $py -c "import yaml" 2>$null
if ($LASTEXITCODE -ne 0) { & $py -m pip install --quiet pyyaml }

$target = if ($Mode -eq 'surfing') { 'android' } else { 'flclash' }
$tmp = Join-Path $env:TEMP "vps-$target.yaml"
& $py (Join-Path $root '内部脚本-不用动\build.py') --target $target --out $tmp
if ($LASTEXITCODE -ne 0) { Warn '生成配置失败'; exit 1 }

# ======================================================
#  分支 A：无 root -> FlClash
# ======================================================
if ($Mode -eq 'flclash') {
    $pkg = 'com.follow.clash'
    $installed = (adb -s $dev shell "pm list packages $pkg" 2>&1) -match $pkg

    if (-not $installed) {
        $localApk = & (Join-Path $root '内部脚本-不用动\fetch-assets.ps1') -FlClash
        if (-not $localApk -or -not (Test-Path $localApk)) {
            Warn 'FlClash 下载失败。检查代理，或手动把 arm64 apk 放到'
            Warn '附件-程序与开机脚本\FlClash.apk 后重跑'
            exit 1
        }
        $mb = [math]::Round((Get-Item $localApk).Length / 1MB, 1)
        Say "安装内置 FlClash（$mb MB）"
        adb -s $dev install -r $localApk 2>&1 | Select-Object -Last 3
        $installed = (adb -s $dev shell "pm list packages $pkg" 2>&1) -match $pkg
        if (-not $installed) {
            Warn '安装失败。手机上如果弹了「禁止安装未知来源」，去设置里允许一次再重跑'
            exit 1
        }
    } else {
        Say 'FlClash 已安装'
    }

    # 推配置：优先 /sdcard/Download，失败退到 /data/local/tmp
    $remoteName = 'vps-flclash.yaml'
    $pushed = $false
    foreach ($dir in @('/sdcard/Download', '/sdcard', '/data/local/tmp')) {
        adb -s $dev push $tmp "$dir/$remoteName" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Say "配置已放到 $dir/$remoteName"
            $pushed = $true
            break
        }
    }
    if (-not $pushed) { Warn "配置推送失败，文件在 $tmp" }

    Write-Host ''
    Info '接下来在手机上操作（30 秒）：'
    Info '  1. 打开 FlClash'
    Info "  2. 配置 -> 从文件导入 -> 选 $remoteName"
    Info '  3. 回首页点「启动」'
    Info '  4. 浏览器开 https://ip.sb 应显示你的服务器 IP'
    Write-Host ''

    if ($installed) {
        Say '尝试直接拉起 FlClash'
        adb -s $dev shell "monkey -p $pkg -c android.intent.category.LAUNCHER 1" 2>&1 | Select-Object -Last 1
    }
    exit 0
}

# ======================================================
#  分支 B：有 root -> Surfing
# ======================================================
$modInstalled = (adb -s $dev shell 'su -c "ls -d /data/adb/modules/Surfing 2>/dev/null"' 2>&1) -match 'Surfing'
if (-not $modInstalled) {
    Warn '未检测到 Surfing 模块'
    $zip = & (Join-Path $root '内部脚本-不用动\fetch-assets.ps1') -Surfing
    if (-not $zip -or -not (Test-Path $zip)) { Warn 'Surfing 模块包下载失败，检查代理后重跑'; exit 1 }

    Say '安装 Surfing 模块'
    adb -s $dev push $zip /data/local/tmp/surfing.zip | Out-Null
    $mgr = (adb -s $dev shell 'su -c "command -v magisk || command -v ksud || command -v apd"' 2>&1)
    if ($mgr -match 'magisk') {
        adb -s $dev shell 'su -c "magisk --install-module /data/local/tmp/surfing.zip"'
    } elseif ($mgr -match 'ksud') {
        adb -s $dev shell 'su -c "ksud module install /data/local/tmp/surfing.zip"'
    } else {
        Warn '认不出 root 管理器，请手动安装模块后重启再跑'
        exit 1
    }
    Say '模块已安装，重启手机后再跑一次本脚本'
    exit 0
}

Say '推送 clash 配置'
adb -s $dev push $tmp /data/local/tmp/surfing-config.yaml | Out-Null
adb -s $dev shell 'su -c "cp /data/local/tmp/surfing-config.yaml /data/adb/box_bll/clash/config.yaml; cp /data/local/tmp/surfing-config.yaml /data/adb/box_bll/clash/config.our.yaml; chown root:net_admin /data/adb/box_bll/clash/config.yaml /data/adb/box_bll/clash/config.our.yaml; chmod 644 /data/adb/box_bll/clash/config.yaml /data/adb/box_bll/clash/config.our.yaml"'

$assetDir = Join-Path $root '附件-程序与开机脚本\android'
if (Test-Path $assetDir) {
    Say '推送开机脚本'
    foreach ($f in @('99-killswitch.sh', '97-clash-watchdog.sh', '98-surf-config-guard.sh', 'Surfing_service.sh')) {
        $src = Join-Path $assetDir $f
        if (Test-Path $src) {
            adb -s $dev push $src "/data/local/tmp/$f" | Out-Null
            adb -s $dev shell "su -c `"cp /data/local/tmp/$f /data/adb/service.d/$f; chmod 755 /data/adb/service.d/$f; chown 0:0 /data/adb/service.d/$f`""
        }
    }
}

Say '重启 Surfing 内核'
adb -s $dev shell 'su -c "sh /data/adb/box_bll/scripts/box.service stop >/dev/null 2>&1; sleep 2; sh /data/adb/box_bll/scripts/box.service start"' 2>&1 | Select-Object -Last 3
Start-Sleep -Seconds 10

$p = (adb -s $dev shell 'su -c "pidof clash"' 2>&1).Trim()
"clash pid: $(if ($p) { $p } else { '未运行' })"
$got = (adb -s $dev shell 'su -c "curl -s -m 10 https://ip.sb"' 2>&1).Trim()
Write-Host "出口 IP: $got"
if ($got -eq $ip) { Say "OK — 出口 $ip" } else { Warn '出口不对，检查配置或模块状态' }
