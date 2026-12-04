# 给 AI 看的说明

> 如果你要把这个包交给 AI 操作，从下面 `=== PROMPT 开始 ===` 到 `=== PROMPT 结束 ===` 整段复制粘贴给它即可。
> 后面的「参考」部分是给人和 AI 共用的细节。

---

=== PROMPT 开始 ===

你正在协助操作一个名为「VPS代理一键部署」的本地部署包，目录结构固定，不要改名、不要移动文件。

## 开始前必须先问用户

**不要直接开跑。先问这四个问题，拿到答案再动手：**

1. 服务器 IP 是多少？
2. 服务器 root 密码是多少？（首次部署用，部署完会自动禁用）
3. 安卓手机有没有 root（Magisk / KernelSU / APatch）？
4. 有没有机场订阅？

拿到答案之后：

- 把 IP 和密码写进 `00-先填这个-服务器地址和密码.env`
- **手机有 root** → 走 Surfing 分支（TPROXY，全局透明，推荐）
- **手机没有 root** → 走 FlClash 分支（VpnService，配置导入即用）
- 机场订阅按下面的规则处理

如果用户说「不确定有没有 root」，让他在手机上打开 Termux 敲 `su`，能进 root shell 就是有；或者直接跑 `03-第三步-双击部署手机.bat`，脚本自己会检测并按结果选分支。

### 第 4 个问题：机场订阅怎么处理

**用户说「有」：**

| 用户给的形态 | 你怎么做 |
|---|---|
| 明确说不要机场 | 把 `00-先填这个-服务器地址和密码.env` 的 `USE_AIRPORT` 设成 `0`，生成的配置里 `高速-机场` 会退化成只含 `VPS-链路` 的 select 组 |
| 直接甩了 `.yaml` / `.yml` 文件 | 复制进 `机场订阅-放这里\`，文件名随意 |
| 给了订阅链接（http/https URL） | 试着下下来：`curl.exe -L -o "机场订阅-放这里\订阅.yaml" "<链接>"` |
| 说「有，但一会儿再给」 | 先干净跑完，告诉他之后把 yaml 丢进目录，重跑 `02` 和 `03` 两步即可 |
| 给了 Clash 分享链接（`clash://`）或 base64 | 让他用 Clash/FlClash 客户端导出成 yaml，或把客户端里的配置另存为文件 |

订阅链接下载失败（常见于需要特定 UA 或要挂梯子才能访问）时，明确告诉用户：

> 用浏览器打开那个订阅链接，页面内容全选复制，另存为 `机场订阅-放这里\任意名字.yaml`

多个机场可以同时放，脚本会自动合并去重。

**用户说「没有」：**

照常往下走，生成的是「无机场版」，但要提前讲清后果：

- 机场节点为空，`高速-机场` 组退化成只含 `VPS-链路` 的 select 组
- 下载 / Google / 流媒体 / GitHub 这些流量也会走 VPS，速度取决于 VPS 带宽，可能偏慢，大流量还可能跑超
- 以后想加：把 yaml 丢进 `机场订阅-放这里\`，重跑 `02` 和 `03` 就行，服务器不用动

**不要替用户编造订阅内容**，也不要从网上找来路不明的免费节点塞进去。

### 第 4.5 个动作：确认能不能解析

放好订阅后，跑一次自检，把结果报给用户：

```powershell
python 内部脚本-不用动\build.py --airport-only
```

不需要先跑第一步，只解析订阅。关注输出：

```
[airport] xxx.yaml: N 个节点
[vps] 服务器 <IP> 地区 JP (Japan)
[geo] 同地区(JP) 命中 M / N
[airport] 采用 M 个（同地区 JP）
```

- 如果 `M = 0`，说明这个机场没有和 VPS 同国家的节点，会自动退到邻近地区 → 前 8 个
- 如果显示「无机场」，说明订阅没被读到，检查文件是不是放在 `机场订阅-放这里\` 且后缀是 `.yaml`/`.yml`

把这些数字告诉用户，让他知道到底挑中了哪几个节点。

`step3-deploy-android.ps1` 支持强制指定：

```powershell
powershell -ExecutionPolicy Bypass -File .\step3-deploy-android.ps1 -Mode surfing
powershell -ExecutionPolicy Bypass -File .\step3-deploy-android.ps1 -Mode flclash
powershell -ExecutionPolicy Bypass -File .\step3-deploy-android.ps1
```

## 两套安卓方案的区别

| | Surfing（有 root） | FlClash（无 root） |
|---|---|---|
| 配置目标 | `--target android` | `--target flclash` |
| 工作方式 | TPROXY + iptables，全局透明 | VpnService，App 内开 VPN |
| 端口 | mixed 7890 / redir 7891 / tproxy 1536 | mixed 7890，TUN 由 App 管 |
| killswitch | service.d 脚本硬阻断 | 无（App 掉线即断） |
| 部署方式 | adb + su 推配置 | 推 yaml + 用户手动导入 |

FlClash 分支脚本会自动：生成 `vps-flclash.yaml` → 推到 `/sdcard/Download/` → 检查 `com.follow.clash` 是否安装 → 没装就调 `内部脚本-不用动\fetch-assets.ps1 -FlClash` 从 GitHub Releases 下 arm64 apk，再 `adb install` → 最后拉起 App。
注意：FlClash 只用于**手机无 root** 的情况，电脑端一律用 Surfing 的 Windows 版。

## 这个包干什么

把一台全新 Linux 服务器（Debian/Ubuntu/CentOS/Rocky/Alma/Fedora 等，脚本自动识别发行版）配成 vless reality + shadowsocks 代理节点，然后自动生成 Windows（mihomo TUN）和 Android（Surfing 模块 TPROXY）两端的配置。三端出口统一到这台服务器，Claude/Anthropic 相关域名走它，UDP 全拒，国内直连。

## 目录

```
00-先填这个-服务器地址和密码.env      唯一需要人工填写的文件
01-第一步-双击部署服务器.bat          双击运行，内部调 step1-deploy-server.ps1
01-第一步-部署服务器-手动版.sh        服务器端执行体（手动方式用）
02-第二步-双击部署电脑-需管理员.bat   双击运行，自动 UAC 提权，内部调 step2-deploy-pc.ps1
03-第三步-双击部署手机.bat            双击运行，内部调 step3-deploy-android.ps1
说明-先看这个.md                     给人看的说明
给AI看的说明.md                      本文件
机场订阅-放这里\                     机场 Clash yaml 丢进来，自动按地区筛选
配置模板\                            config-pc / config-android / sing-box 三个模板
step1-deploy-server.ps1            服务器部署 PowerShell 主体
step2-deploy-pc.ps1                PC 部署主体
step3-deploy-android.ps1           安卓部署主体
内部脚本-不用动\bootstrap.py          登录/上传/执行/下载
内部脚本-不用动\build.py              解析机场 + 渲染配置
附件-程序与开机脚本\pc\               Surfing 启动脚本、Claude 锁、IPv6 兜底
附件-程序与开机脚本\android\          service.d 四个开机脚本
内部脚本-不用动\fetch-assets.ps1               按需从 GitHub 下载 FlClash / Surfing
（安装包不打包，运行时下载）
```

## 标准流程（顺序不能颠倒）

> **必须 先 PC、后安卓。** 安卓那步要联网下 FlClash，靠的是第 2 步配好的电脑代理。
> 如果先跑安卓，GitHub 大概率下不动，FlClash 就装不上。

1. 让用户编辑 `00-先填这个-服务器地址和密码.env`，至少填 `SERVER_IP` 和 `ROOT_PASSWORD`，其余留空。
2. 双击 `01-第一步-双击部署服务器.bat`（或 PowerShell 里跑 `step1-deploy-server.ps1`）。密码登录 → 写公钥 → 上传 → 执行部署 → 取回 `01-服务器参数-自动生成勿改.env`。完成后服务器关闭密码登录。
3. 双击 `02-第二步-双击部署电脑-需管理员.bat`（会自动提权）。缺 mihomo 自动下载，生成配置，应用防火墙，启动并验证出口。
   FlClash APK **不打包**，脚本用 `fetch-assets.ps1` 从 GitHub Releases 取 arm64 版，需要代理能上 GitHub。
4. 确认电脑出口正确后再动手机：

   ```powershell
   curl.exe -s https://ip.sb     # 必须等于 SERVER_IP
   ```

   然后手机开 USB 调试、双击 `03-第三步-双击部署手机.bat`。脚本自己检测 root 选分支。

## 参数含义（00-先填这个 里的）

| 键 | 含义 |
|---|---|
| `SERVER_IP` | 必填，服务器公网 IP |
| `ROOT_PASSWORD` | 首次必填，部署后自动失效，可清空 |
| `SSH_PORT` | 默认 22 |
| `VLESS_PORT` / `SS_PORT` | 默认 8443 / 8388 |
| `SNI` | reality 伪装域名，默认 www.microsoft.com |
| `UUID` / `REALITY_PRIVATE_KEY` / `REALITY_PUBLIC_KEY` / `SHORT_ID` / `SS_PASSWORD` | 留空自动生成，一般不要手填 |
| `AIRPORT_SAME_COUNTRY` | 1 = 只选与 VPS 同国家的机场节点 |
| `AIRPORT_FALLBACK_TOP` | 没有同国家节点时取前几个，默认 8 |
| `AIRPORT_COUNTRY` | 留空自动查 VPS 国家，可强制填 JP/US/HK |

## 机场筛选逻辑（build.py 内部）

读 `机场订阅-放这里\*.yaml` → 跳过名称含「剩余流量/套餐/到期/官网」的条目 → 节点 `server` 是域名的用 **DoH**（dns.google）解析真实 IP，因为本地 DNS 被 fake-ip 污染 → 批量 GeoIP（ip-api.com，分批 25，带缓存 `_geoip-cache.json`）→ 只留与 VPS 同国家 → 没有就按邻近地区映射（JP→HK/TW/KR/SG）→ 再没有取前 N → 统一改名 `机场1..N` → `高速-机场` 为 fallback 组（成员 = 机场节点 + `VPS-链路`）。

不在这里做本地测速：TUN 会接管 TCP 握手，测出来都是 ~1ms，没有意义；运行时由 fallback 组自己择优。

## 你必须做的验证

服务器部署完成后：

```bash
ssh root@<SERVER_IP> "systemctl is-active sing-box fail2ban ssh; ss -lntp | grep -E ':8443|:8388'"
```

PC 部署完成后：

```powershell
curl.exe -s https://ip.sb     # 必须等于 SERVER_IP
Get-NetFirewallRule -DisplayName 'KS-Claude-GLOBAL' | Select Enabled
```

安卓部署完成后：

```powershell
adb shell "su -c 'pidof clash'"
adb shell "su -c 'curl -s -m 10 https://ip.sb'"     # 必须等于 SERVER_IP
adb shell "su -c 'iptables -S KS_OUT | head -1'"    # 应有 -N KS_OUT
```

## 排错对照

| 现象 | 原因 | 处理 |
|---|---|---|
| `Error reading SSH protocol banner` | `00-...env` 里的 IP 写错，或和 `01-服务器参数` 里的旧 IP 冲突 | 检查两个文件里的 `SERVER_IP` 是否一致 |
| 密码登录被拒 `BadAuthenticationType` | 服务器已禁用密码（正常） | 改用本机密钥 `~/.ssh/vps_ed25519` |
| 提示「找不到 python」 | 未装 Python 3 | 装 Python 3 并勾选 Add to PATH |
| 提示缺少 paramiko / pyyaml | 依赖缺失 | `python -m pip install paramiko pyyaml` |
| GeoIP 全是 `??` | DoH 解析失败或本地 DNS 污染 | 确认能访问 `dns.google`，或 `AIRPORT_COUNTRY=JP` 强制指定 |
| 生成配置里没有机场节点 | `机场订阅-放这里\` 为空，或无同国家节点 | 属预期行为，会退化为只含 `VPS-链路` 的 select 组 |
| 手机 `pidof clash` 为空 | 模块未启动 | `adb shell "su -c 'sh /data/adb/box_bll/scripts/box.service start'"` |
| 手机提示没有 root | su 不可用 | 跳过安卓端，或先解决 root |
| 出口 IP 不等于 SERVER_IP | 配置未生效或规则被改 | 查 `D:\SurfingWin\config\config.yaml` 的 `server:` 字段 |

## 禁止事项

- 不要修改 `01-服务器参数-自动生成勿改.env`，它是部署产物
- 不要改 `内部脚本-不用动\` 里的逻辑，除非用户明确要求
- 不要删除 `附件-程序与开机脚本\pc` 和 `android` 子目录，PC/安卓脚本依赖它们（apk/zip 按需下载，不在包里）
- 不要在服务器上改 `/etc/sing-box/config.json` 后忘记 `systemctl restart sing-box`
- 不要把 `01-服务器参数-自动生成勿改.env` 的内容（含 reality 公钥、ss 密码）发到外部
- 不要用 `curl -k` 之类跳过验证的方式判断服务是否正常，优先看 `systemctl is-active` 和端口监听

=== PROMPT 结束 ===

---

## 参考：部署产物长什么样

### 服务器

```
/etc/sing-box/config.json      vless:8443 (reality, flow xtls-rprx-vision) + ss:8388
/root/deploy/                  上传过来的脚本与参数
ufw                             放行 22、8443、8388(tcp+udp)
/etc/ssh/sshd_config            PasswordAuthentication no（authorized_keys 非空时）
/etc/fail2ban/jail.local        sshd，5 次失败封 1 小时
```

### PC

```
D:\SurfingWin\bin\clash-amd64.exe
D:\SurfingWin\config\config.yaml        生成的配置（TUN，mixed 7897，controller 9090）
D:\SurfingWin\scripts\                  Surfing 启动脚本
C:\ClaudeLock\                          Claude 网段锁 + IPv6 兜底 + QUIC 关闭
防火墙规则                              KS-Claude-GLOBAL / -V6 / A101~A104 / Block IPv6 Outbound
```

### 安卓

```
/data/adb/box_bll/clash/config.yaml     生成的配置（TPROXY，mixed 7890，tproxy 1536）
/data/adb/service.d/99-killswitch.sh    Claude 网段出站阻断
/data/adb/service.d/97-clash-watchdog.sh 掉线守护
/data/adb/service.d/98-surf-config-guard.sh 配置守卫
/data/adb/service.d/Surfing_service.sh  启动
```

### 分流规则要点（两端同源）

```
DST-PORT,853                          REJECT-DROP   掐 DoT
Claude 域名 / anthropic.com 等        出口-VPS
IP-CIDR,<服务器IP>/32                 DIRECT        管理通道不走隧道
AND(NETWORK,udp + Claude 域名)        REJECT-DROP   Claude 只许 TCP
NETWORK,udp                           REJECT        兜底拒 UDP（REJECT 不是 DROP，见下）
QQ/微信 图片头像文件 CDN              DIRECT        qpic.cn / gtimg.cn / qlogo.cn 等
下载 / Google / 流媒体               高速-机场
MATCH                                出口-VPS
```

### 2026-12-04 的三处修正（三份模板已同步）

1. **`secret` 置空**。以前是 `8ef21a0d0c6e7c9a`，浏览器裸开 `http://127.0.0.1:9090/`
   一律 `{"message":"Unauthorized"}`，SurfingTile 也读不到状态、显示 `Stopped / N/A`。
   置空后两端直接 200；PC 的 controller 仍只绑 `127.0.0.1`。
   安卓绑 `0.0.0.0:9090`，空密钥意味着同局域网能控制，别在不可信 WiFi 下用。
2. **`NETWORK,udp` 改 `REJECT`**。DROP 会让 QQ 的 QUIC 首包干等超时才回落 TCP，
   换成 REJECT 客户端立刻失败重试，图片秒开。Claude 那 15 条 `AND(...)` 保持 `REJECT-DROP` 不动。
3. **`tun.mtu: 1500 → 1420`**。家宽 PPPoE 是 1492/1480，1500 的大包会被黑洞重传。

配套：`nameserver-policy` 加 `+.qpic.cn` / `+.gtimg.cn` / `+.qlogo.cn` 走 `doh.pub`；
`fake-ip-filter` 加 `+.qpic.cn` / `+.gtimg.cn` / `+.qlogo.cn` / `+.myqcloud.com` 拿真实 IP。

### 机场节点不要写死 IP

`build.py` 从 `机场订阅-放这里\*.yaml` 取节点，订阅里是 `<节点域名>` 这类域名 —— 
保持域名即可，机场换 IP 会自动跟随。手动维护的 `chain2\gen3.py` 曾经写死过
`18.179.186.174` 等旧 IP，2026-12-04 四个节点全 `Timeout`，现已改回域名。

## 参考：手动方式（没有 Python 时）

```bash
scp -r 01-第一步-部署服务器-手动版.sh "00-先填这个-服务器地址和密码.env" 配置模板 root@IP:/root/deploy/
ssh root@IP
cd /root/deploy && chmod +x 01-第一步-部署服务器-手动版.sh && ./01-第一步-部署服务器-手动版.sh
# 完成后把 /root/deploy/01-服务器参数-自动生成勿改.env 拷回本地包目录
```

PC / 安卓两步仍需要 Python（`build.py` 依赖 pyyaml 做机场解析）。没有 Python 时，可以把模板手工替换占位符：`__SERVER_IP__`、`__VLESS_PORT__`、`__UUID__`、`__PUBLIC_KEY__`、`__SHORT_ID__`、`__SNI__`，并把 `__AIRPORT_PROXIES__` 留空、`__AIRPORT_GROUP__` 替换为只含 `VPS-链路` 的 select 组。
