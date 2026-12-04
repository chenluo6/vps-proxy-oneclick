# 一键部署服务器 —— 在 PC 上双击/运行，全程自动
# 读 00-先填这个-服务器地址和密码.env（IP + root 密码），用 paramiko 登录、上传、执行、取回 01-服务器参数-自动生成勿改.env
# 前提：本机有 Python 3 + paramiko

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Say($m)  { Write-Host "[deploy] $m" -ForegroundColor Green }
function Warn($m) { Write-Host "[warn] $m"   -ForegroundColor Yellow }

# ---------- 1. 环境 ----------
$py = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $py) { Warn '找不到 python，请先安装 Python 3 并勾选 Add to PATH'; exit 1 }

& $py -c "import paramiko" 2>$null
if ($LASTEXITCODE -ne 0) {
    Warn '缺少 paramiko，正在安装…'
    & $py -m pip install --quiet paramiko
    if ($LASTEXITCODE -ne 0) { Warn 'paramiko 安装失败，手动执行：python -m pip install paramiko'; exit 1 }
}

# ---------- 2. 参数 ----------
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

if (-not $envMap['SERVER_IP']) { Warn '00-先填这个-服务器地址和密码.env 里 SERVER_IP 为空'; exit 1 }
if (-not $envMap['ROOT_PASSWORD'] -and -not (Test-Path "$env:USERPROFILE\.ssh\vps_ed25519")) {
    Warn '既没有 ROOT_PASSWORD，也没有本机 SSH 密钥，无法登录'; exit 1
}

Write-Host ''
Say "目标: $($envMap['SERVER_IP']):$(if ($envMap['SSH_PORT']) { $envMap['SSH_PORT'] } else { '22' })"
Write-Host ""

# ---------- 3. 执行 ----------
& $py (Join-Path $root '内部脚本-不用动\bootstrap.py')
if ($LASTEXITCODE -ne 0) { Warn "bootstrap 退出码 $LASTEXITCODE"; exit $LASTEXITCODE }

# ---------- 4. 结果 ----------
$infoPath = Join-Path $root '01-服务器参数-自动生成勿改.env'
if (Test-Path $infoPath) {
    Write-Host ''
    Say '服务器参数：'
    Get-Content $infoPath | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '=' } | ForEach-Object { "  $_" }
    Write-Host ''
    Say '下一步：跑 .\2-PC部署.ps1（管理员）'
    Say '部署已完成会把密码登录关掉，00-先填这个-服务器地址和密码.env 里的 ROOT_PASSWORD 可以清空'
} else {
    Warn '没有拿到 01-服务器参数-自动生成勿改.env，请检查上面的输出'
}
