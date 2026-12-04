#!/usr/bin/env bash
# 从零部署服务器 —— 支持 Debian/Ubuntu/CentOS/Rocky/Alma/Fedora 等主流发行版
# 读 00-先填这个-服务器地址和密码.env；留空的密钥自动生成；结束时写 01-服务器参数-自动生成勿改.env
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ENV="$DIR/00-先填这个-服务器地址和密码.env"
[ -f "$ENV" ] || ENV="$DIR/deploy.env"
if [ -f "$ENV" ]; then
  set -a; . "$ENV"; set +a
else
  echo "[warn] 没找到参数文件，使用默认值"
fi

say()  { printf '\033[1;32m[deploy]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[error]\033[0m %s\n' "$*"; exit 1; }

[ "$(id -u)" -eq 0 ] || die "需要 root"

VLESS_PORT="${VLESS_PORT:-8443}"
SS_PORT="${SS_PORT:-8388}"
SNI="${SNI:-www.microsoft.com}"

# ---------- 0. 识别系统 ----------
[ -f /etc/os-release ] && . /etc/os-release
OS_ID="${ID:-unknown}"
OS_LIKE="${ID_LIKE:-}"
OS_NAME="${PRETTY_NAME:-$OS_ID}"

case "$OS_ID $OS_LIKE" in
  *debian*|*ubuntu*)             FAMILY=debian ;;
  *centos*|*rhel*|*fedora*|*rocky*|*almalinux*|*ol*) FAMILY=rhel ;;
  *arch*)                        FAMILY=arch ;;
  *alpine*)                      FAMILY=alpine ;;
  *)                             FAMILY=unknown ;;
esac
say "系统：$OS_NAME (family=$FAMILY)"

case "$FAMILY" in
  debian) PM=apt ;;
  rhel)   PM=$(command -v dnf >/dev/null 2>&1 && echo dnf || echo yum) ;;
  arch)   PM=pacman ;;
  alpine) PM=apk ;;
  *)      PM="" ;;
esac

if [ -d /run/systemd/system ]; then INIT=systemd; else INIT=other; fi
say "包管理器：${PM:-未知}   init：$INIT"

pm_install() {
  [ -n "$PM" ] || return 1
  case "$PM" in
    apt)    DEBIAN_FRONTEND=noninteractive apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@" ;;
    dnf)    dnf install -y -q "$@" ;;
    yum)    yum install -y -q "$@" ;;
    pacman) pacman -Sy --noconfirm --needed "$@" ;;
    apk)    apk add --no-cache "$@" ;;
    *)      return 1 ;;
  esac
}

# ---------- 1. sing-box ----------
detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64)  echo amd64 ;;
    aarch64|arm64) echo arm64 ;;
    armv7l)        echo armv7 ;;
    i386|i686)     echo 386 ;;
    *)             echo amd64 ;;
  esac
}

install_singbox_binary() {
  local arch ver tmp
  arch="$(detect_arch)"
  ver="$(curl -fsSL -m 15 https://api.github.com/repos/SagerNet/sing-box/releases/latest 2>/dev/null \
        | grep -oE '"tag_name":[[:space:]]*"v[0-9.]+"' | head -1 | grep -oE 'v[0-9.]+' || true)"
  [ -n "$ver" ] || ver="v1.11.0"
  say "下载 sing-box $ver ($arch)"
  tmp="$(mktemp -d)"
  curl -fsSL -m 180 \
    "https://github.com/SagerNet/sing-box/releases/download/${ver}/sing-box-${ver#v}-linux-${arch}.tar.gz" \
    -o "$tmp/sb.tgz" || { rm -rf "$tmp"; return 1; }
  tar -xzf "$tmp/sb.tgz" -C "$tmp"
  install -m 755 "$tmp/sing-box-${ver#v}-linux-${arch}/sing-box" /usr/local/bin/sing-box
  rm -rf "$tmp"
  command -v sing-box >/dev/null
}

if ! command -v sing-box >/dev/null 2>&1; then
  say "安装 sing-box"
  pm_install curl tar ca-certificates >/dev/null 2>&1 || true
  if ! install_singbox_binary; then
    warn "二进制下载失败，尝试包管理器"
    case "$FAMILY" in
      debian)
        curl -fsSL https://sing-box.app/keys/ASC63.gpg -o /usr/share/keyrings/sing-box-keyring.gpg 2>/dev/null && \
        echo "deb [signed-by=/usr/share/keyrings/sing-box-keyring.gpg] https://deb.sagernet.org/ * *" > /etc/apt/sources.list.d/sing-box.list && \
        pm_install sing-box || die "sing-box 安装失败"
        ;;
      rhel)
        curl -fsSL https://rpm.sagernet.org/sagernet.repo -o /etc/yum.repos.d/sagernet.repo 2>/dev/null && \
        pm_install sing-box || die "sing-box 安装失败"
        ;;
      *) die "无法安装 sing-box，请手动放置二进制到 /usr/local/bin/sing-box" ;;
    esac
  fi
fi
sing-box version | head -1

# ---------- 2. 生成缺失参数 ----------
if [ -z "${UUID:-}" ]; then UUID="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || uuidgen)"; say "生成 UUID: $UUID"; fi

if [ -z "${REALITY_PRIVATE_KEY:-}" ] || [ -z "${REALITY_PUBLIC_KEY:-}" ]; then
  say "生成 reality 密钥对"
  KP="$(sing-box generate reality-keypair)"
  REALITY_PRIVATE_KEY="$(printf '%s\n' "$KP" | awk -F': *' '/PrivateKey/{print $2}')"
  REALITY_PUBLIC_KEY="$(printf '%s\n' "$KP" | awk -F': *' '/PublicKey/{print $2}')"
fi

if [ -z "${SHORT_ID:-}" ]; then
  SHORT_ID="$( (openssl rand -hex 8 2>/dev/null) || (head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n') )"
  say "生成 short-id: $SHORT_ID"
fi

if [ -z "${SS_PASSWORD:-}" ]; then
  SS_PASSWORD="$( (openssl rand -base64 16 2>/dev/null) || (head -c 16 /dev/urandom | base64) )"
  say "生成 shadowsocks 密码"
fi

# ---------- 3. 写配置 ----------
say "写入 /etc/sing-box/config.json"
mkdir -p /etc/sing-box
cat > /etc/sing-box/config.json <<JSON
{
  "log": { "level": "info", "timestamp": true },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-in",
      "listen": "::",
      "listen_port": ${VLESS_PORT},
      "users": [{ "uuid": "${UUID}", "flow": "xtls-rprx-vision" }],
      "tls": {
        "enabled": true,
        "server_name": "${SNI}",
        "reality": {
          "enabled": true,
          "handshake": { "server": "${SNI}", "server_port": 443 },
          "private_key": "${REALITY_PRIVATE_KEY}",
          "short_id": ["${SHORT_ID}"]
        }
      }
    },
    {
      "type": "shadowsocks",
      "tag": "ss2022-in",
      "listen": "::",
      "listen_port": ${SS_PORT},
      "method": "2022-blake3-aes-128-gcm",
      "password": "${SS_PASSWORD}"
    }
  ],
  "outbounds": [{ "type": "direct", "tag": "direct" }]
}
JSON

sing-box check -c /etc/sing-box/config.json || die "配置校验失败"

# ---------- 4. 注册服务 ----------
if [ "$INIT" = systemd ]; then
  if [ ! -f /usr/lib/systemd/system/sing-box.service ] && [ ! -f /etc/systemd/system/sing-box.service ]; then
    say "写 systemd unit"
    cat > /etc/systemd/system/sing-box.service <<'UNIT'
[Unit]
Description=sing-box service
Documentation=https://sing-box.sagernet.org
After=network-online.target nss-lookup.target
Wants=network-online.target

[Service]
CapabilityBoundingSet=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_SYS_PTRACE
AmbientCapabilities=CAP_NET_ADMIN CAP_NET_BIND_SERVICE CAP_NET_RAW CAP_SYS_PTRACE
ExecStart=/usr/local/bin/sing-box run -c /etc/sing-box/config.json
Restart=on-failure
RestartSec=3
LimitNOFILE=infinity

[Install]
WantedBy=multi-user.target
UNIT
  fi
  systemctl daemon-reload
  systemctl enable sing-box >/dev/null 2>&1 || true
  systemctl restart sing-box
  sleep 2
  systemctl is-active sing-box >/dev/null || { journalctl -u sing-box -n 20 --no-pager; die "sing-box 未启动"; }
  say "sing-box 已启动"
else
  warn "非 systemd 系统，请手动守护：nohup sing-box run -c /etc/sing-box/config.json &"
fi

# ---------- 5. 防火墙 ----------
say "配置防火墙"
open_port() {
  local port="$1" proto="$2"
  if command -v ufw >/dev/null 2>&1; then
    ufw allow "${port}/${proto}" >/dev/null 2>&1 || true
  elif command -v firewall-cmd >/dev/null 2>&1; then
    firewall-cmd --permanent --add-port="${port}/${proto}" >/dev/null 2>&1 || true
  fi
}

if ! command -v ufw >/dev/null 2>&1 && ! command -v firewall-cmd >/dev/null 2>&1; then
  case "$FAMILY" in
    debian) pm_install ufw >/dev/null 2>&1 || true ;;
    rhel)   pm_install firewalld >/dev/null 2>&1 || true; systemctl enable --now firewalld >/dev/null 2>&1 || true ;;
  esac
fi

open_port 22 tcp
open_port "$VLESS_PORT" tcp
open_port "$SS_PORT" tcp
open_port "$SS_PORT" udp

if command -v ufw >/dev/null 2>&1; then
  ufw --force enable >/dev/null 2>&1 || true
  say "ufw 已启用"
elif command -v firewall-cmd >/dev/null 2>&1; then
  firewall-cmd --reload >/dev/null 2>&1 || true
  say "firewalld 已放行端口"
else
  warn "没有识别到防火墙工具，跳过（云厂商安全组记得自己开 ${VLESS_PORT} / ${SS_PORT}）"
fi

# ---------- 6. SSH 加固 ----------
SSHD_CONF=/etc/ssh/sshd_config
if [ -s /root/.ssh/authorized_keys ] && [ -f "$SSHD_CONF" ]; then
  sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' "$SSHD_CONF"
  grep -q '^PasswordAuthentication' "$SSHD_CONF" || echo 'PasswordAuthentication no' >> "$SSHD_CONF"
  systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || warn "重启 ssh 失败，请手动检查"
  say "已禁用 SSH 密码登录"
else
  warn "authorized_keys 为空或找不到 sshd_config，跳过禁密码（先 ssh-copy-id 再重跑）"
fi

# ---------- 7. fail2ban ----------
say "安装 fail2ban"
if pm_install fail2ban >/dev/null 2>&1 || command -v fail2ban-client >/dev/null 2>&1; then
  mkdir -p /etc/fail2ban
  printf '[sshd]\nenabled = true\nport = ssh\nmaxretry = 5\nbantime = 3600\nfindtime = 600\n' > /etc/fail2ban/jail.local
  systemctl enable --now fail2ban >/dev/null 2>&1 || systemctl restart fail2ban >/dev/null 2>&1 || true
  fail2ban-client status sshd 2>/dev/null | grep -E 'Currently banned|Total banned' || true
else
  warn "fail2ban 安装失败，跳过（不影响代理）"
fi

# ---------- 8. 输出 ----------
IP="$(curl -s -m 8 https://api.ipify.org 2>/dev/null || curl -s -m 8 https://ip.sb 2>/dev/null || echo '<填你的IP>')"
[ -n "${SERVER_IP:-}" ] && IP="$SERVER_IP"

cat > "$DIR/01-服务器参数-自动生成勿改.env" <<ENV
# 由部署脚本生成，客户端脚本会自动读取
SERVER_IP=$IP
VLESS_PORT=$VLESS_PORT
SS_PORT=$SS_PORT
SNI=$SNI
UUID=$UUID
REALITY_PUBLIC_KEY=$REALITY_PUBLIC_KEY
SHORT_ID=$SHORT_ID
SS_METHOD=2022-blake3-aes-128-gcm
SS_PASSWORD=$SS_PASSWORD
ENV

cat <<EOF

==================================================
部署完成（$OS_NAME）
==================================================
出口 IP        $IP
vless          $IP:$VLESS_PORT  reality  SNI=$SNI
uuid           $UUID
public-key     $REALITY_PUBLIC_KEY
short-id       $SHORT_ID
shadowsocks    $IP:$SS_PORT  2022-blake3-aes-128-gcm
ss password    $SS_PASSWORD

参数已写入 01-服务器参数-自动生成勿改.env
下一步：把它拷回 PC 的部署包，再跑 02 / 03 脚本
自检：curl -s https://ip.sb
==================================================
EOF
