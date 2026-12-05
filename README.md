# VPS 代理一键部署（Surfing 主力 / FlClash 备用于安卓无 root）

自建 VPS 出站 + 规则分流 + 断线保护的一键部署包。

- **电脑端**：用 **Surfing 的 Windows 版**（内置 mihomo 内核，TUN 模式）
- **手机端（有 root）**：用 **Surfing 模块**（Magisk / KernelSU / APatch，也就是常说的 sur，TPROXY 模式）
- **手机端（无 root）**：用 **FlClash**（就是普通 APK，导入同一份配置）

三端共用同一份分流规则和同一套 Claude 网段封锁。

服务器只跑 sing-box（VLESS+Reality 8443 / Shadowsocks 8388），
本地用 mihomo 内核做规则分流，出口统一落在这台 VPS 上。

---

## 结构

```
本机 ──┬── Claude / OpenAI / 其他 ── 出口-VPS ── 自建 VPS ── 目标
       └── 下载 / 游戏 / 流媒体 ──── 高速-机场 ── 机场节点 ── 目标
```

- `出口-VPS`：select 组，只有一个成员 `VPS-链路`。**没有兜底**，VPS 挂了就是挂，
  不会把流量转到机场去。
- `高速-机场`：fallback 组，机场节点优先，全挂时退到 `VPS-链路`。
- 规则里 Claude / Anthropic 一口气钉死在 `出口-VPS`，位置在所有国内规则之前。

## 三步部署

| 步骤 | 做什么 | 文件 |
|---|---|---|
| 1 | 填服务器地址和密码，跑服务器脚本 | `00-先填这个-服务器地址和密码.env` → `01-第一步-双击部署服务器.bat` |
| 2 | 部署电脑端（需要管理员） | `02-第二步-双击部署电脑-需管理员.bat` |
| 3 | 部署手机端（需要 adb + root） | `03-第三步-双击部署手机.bat` |

部署完打开 `自检面板.html` 检查出口 IP、DNS、WebRTC、时区。

## 用不用机场

`00-先填这个-服务器地址和密码.env` 里有一个开关：

```ini
# 1 = 有订阅就用（没有订阅时自动只用 VPS）
# 0 = 强制不使用机场，所有流量都走 VPS
USE_AIRPORT=1
```

两种模式生成出来的配置差在这里：

| 模式 | proxies | `高速-机场` 组 |
|---|---|---|
| `USE_AIRPORT=1` + 有订阅 | VPS-链路 + 机场1..N | **fallback**：机场优先，全挂时退到 VPS |
| `USE_AIRPORT=1` + 没订阅 | 只有 VPS-链路 | **select**：只有 VPS-链路 |
| `USE_AIRPORT=0` | 只有 VPS-链路 | **select**：只有 VPS-链路 |

`USE_AIRPORT=0` 时不管 `机场订阅-放这里\` 里有没有文件，一律生成纯 VPS 配置，
下载、游戏、流媒体这些原本走机场的流量也一并走 VPS。

同时 `build.py` 会**自动剔除所有出口为 `高速-机场` 的规则** —— 纯 VPS 模式下这些规则
的效果与 `MATCH,出口-VPS` 完全一样，删掉后行为不变，规则表从 212 条降到 137 条：

| 出口 | 条数 | 作用 |
|---|---|---|
| `出口-VPS` | 68 | Claude / OpenAI / Google 账号 / iP 检测站 |
| `DIRECT` | 33 | 国内站点、局域网 |
| `REJECT` | 20 | 广告埋点、WebRTC STUN |
| `REJECT-DROP` | 16 | Claude 的 UDP |

分流语义只剩「直连 / 拦截 / 走 VPS」三类，看配置文件时一眼能读完。
把 `USE_AIRPORT` 改回 `1`，这 72 条规则会自动全部回来 —— 不需要手工维护两份规则表。

无论哪种模式，**Claude / Anthropic 相关域名始终只走 `出口-VPS`**，不会因为开了机场而改道。

机场订阅放 `机场订阅-放这里\`，文件名随意，`build.py` 会自动解析、按国家筛、改名成 `机场1..N`。

## 分流规则怎么排的

规则自上而下匹配，第一条命中的决定出口。关键段落按顺序：

| 位置 | 段落 | 干什么 |
|---|---|---|
| 3.8 | 更新包与 Google 账号 | `downloads.claude.ai` / `storage.googleapis.com` 走机场（大文件）；Google 账号 / Play / GMS 共 11 个域名走 VPS（会话 IP 一致） |
| 3.9 | Claude 全协议红线 | Claude / Anthropic 的 UDP 全封，IPv4 + IPv6 网段一起锁 |
| 3.95 | Telegram 语音 | TG 的四组 IP 段，UDP 走 VPS，TCP 仍走机场 |
| 3.96 | WebRTC STUN | 3478 / 19302-19309 直接 REJECT，浏览器不再漏 UDP 出口 |
| 4 | Claude 主体 | `anthropic.com` / `claude.ai` / `claude.com` / `IP-CIDR 160.79.104.0/21` 钉死 VPS |
| 5 | 其他 AI | `openai.com` / `chatgpt.com` 走 VPS，不给机场 |
| 6 | Google | `RULE-SET,google` 走机场（下载、YouTube 等大流量） |
| 7 | 广告拦截 | 各类埋点域名 REJECT |
| 8 | 国内直连 | `rule-set:cn` / `cn-ip` 走 DIRECT |
| 9 | 高速 | 流媒体、GitHub、Telegram 的 TCP 走机场 |
| 9.9 | UDP 兜底 | `NETWORK,udp,REJECT`，放在最后，让前面一百多条先匹配 |
| 10 | 兜底 | `MATCH,出口-VPS` |

### 四个容易踩的点

**UDP 兜底必须放最后。** 规则匹配是一次性的，命中第一条就停。`NETWORK,udp,REJECT` 放在前面会把 Telegram 语音、游戏联机、QUIC 一起掐死，表现就是语音通话「接続できません」、游戏连不上房间。

**更新包和主体走不同出口。** `downloads.claude.ai` 和 `storage.googleapis.com` 体积大（几十到几百 MB），走机场不占 VPS 上行；`claude.ai` / `anthropic.com` 走 VPS。所以更新包那两条必须写在 `DOMAIN-SUFFIX,claude.ai` **之前**，写在后面会被通配吃掉，更新又回到 VPS 窄带。

**Google 账号域名要写全。** Play 的登录在 `accounts.google.com`，拉数据在 `play.googleapis.com`，推送在 `mtalk.google.com`，下载在 `dl.google.com`。前三个必须同一个出口，少写一个就会出现「Google Play に接続できませんでした」或「无法读取订阅信息」。下载 CDN 可以走机场，不占 VPS 流量。

**STUN 拦截有副作用。** 3.96 拦掉 3478 与 19302-19309 之后，网页版视频会议（Google Meet、腾讯会议网页端）建立不了媒体通道。桌面客户端不受影响。真要用时把这两行注释掉再 reload。

## 客户端下载

### 整套部署包（Release）

👉 https://github.com/chenluo6/vps-proxy-oneclick/releases

`vps-proxy-oneclick-v1.0.0.zip`（165 KB）—— 解压即用，不用 clone 仓库。

```
VPS代理一键部署/
├─ 00-先填这个-服务器地址和密码.env
├─ 01-第一步-双击部署服务器.bat
├─ 02-第二步-双击部署电脑-需管理员.bat
├─ 03-第三步-双击部署手机.bat
├─ 配置模板\  内部脚本-不用动\  附件-程序与开机脚本\
└─ README.md  说明-先看这个.md  自检面板.html
```

压缩包里**不含**客户端安装包，部署时脚本按需去官方仓库取。

### 客户端（走官方仓库）

| 端 | 客户端 | 官方地址 |
|---|---|---|
| **电脑（Windows）** | **SurfingWin** | https://github.com/GitMetaio/SurfingWin/releases |
| **手机（有 root）** | **Surfing 模块**（sur） | https://github.com/GitMetaio/Surfing/releases |
| **手机（无 root）** | **FlClash** | https://github.com/concord-net/FlClash/releases |

> FlClash 仓库已从 `chen08209/FlClash` 迁到 `concord-net/FlClash`，旧地址会 301。

想要完全离线：把上面三个下载下来放进 `附件-程序与开机脚本\`，
命名 `SurfingWin.zip` / `Surfing.zip` / `FlClash.apk`，脚本会优先用本地文件。

### 脚本怎么找安装包

`内部脚本-不用动/fetch-assets.ps1` 三级兜底，依次尝试：

1. **本地文件** —— `附件-程序与开机脚本\` 里匹配 `FlClash*.apk` / `Surfing*.zip`（带版本号的名字也认）
2. **GitHub API** —— 先查本仓库 Release，再查官方仓库
3. **静态链接** —— `https://github.com/chenluo6/vps-proxy-oneclick/releases/latest/download/<文件名>`

第 2 步匿名调用有每小时 60 次的额度，超了会返回 403，这时自动走第 3 步，**不需要 token**。
实测：API 被限流时，48 MB 的 Surfing 包 6.5 秒下完。

部署脚本会先看 `附件-程序与开机脚本\` 里有没有 `FlClash.apk` / `Surfing.zip`，有就直接用；没有就自动下载。
第三步部署手机时会按手机有没有 root 走不同分支：有 root 装 Surfing 模块，没 root 装 FlClash。

也可以手动下，放进那个目录并按上面两个名字改名，就完全离线。

单独下载：

```powershell
# 只取 FlClash（arm64-v8a）
powershell -ExecutionPolicy Bypass -File "内部脚本-不用动\fetch-assets.ps1" -FlClash

# 只取 Surfing 模块包
powershell -ExecutionPolicy Bypass -File "内部脚本-不用动\fetch-assets.ps1" -Surfing
```

下载走这台机器的代理，GitHub 直连不稳，先确认出口 IP 是对的再跑。

## 客户端支持

| 端 | 客户端 | 配置文件 | 说明 |
|---|---|---|---|
| 电脑（Windows） | **SurfingWin** | `配置模板\config-pc.yaml.tpl` | TUN 模式，mixed 7897，controller 9090 |
| 手机（有 root） | **Surfing 模块**（sur） | `配置模板\config-android.yaml.tpl` | TPROXY，mixed 7890，tproxy 1536，controller 0.0.0.0:9090 |
| 手机（有 root） | SurfingTile（sur 磁贴） | 同上 | 磁贴直接读 9090，空密钥即可，不用额外填端口 |
| 手机（无 root） | **FlClash** | `配置模板\config-flclash.yaml.tpl` | 普通 APK，导入配置即可，不碰 iptables |

手机端的 surf 模块目录结构：

```
/data/adb/modules/Surfing/          模块本体
/data/adb/box_bll/bin/clash         内核
/data/adb/box_bll/clash/config.yaml 生效配置（改完同步 config.our.yaml）
/data/adb/box_bll/scripts/          box.service / box.iptables / box.config
/data/adb/service.d/97-clash-watchdog.sh   掉线守护（fail-closed）
/data/adb/service.d/98-surf-config-guard.sh 配置守卫
/data/adb/service.d/99-killswitch.sh       Claude 网段封锁
```

## 目录说明

```
00-先填这个-服务器地址和密码.env   部署参数（模板，默认全空）
01~03-*.bat                        三步部署入口
step1/2/3-*.ps1                    实际执行脚本
配置模板\                          配置模板（占位符由 build.py 填充）
内部脚本-不用动\build.py           按机场订阅 + 模板渲染最终配置
机场订阅-放这里\                    自己把机场订阅 yaml 丢进来
附件-程序与开机脚本\pc\            开机自启、Claude断线保护.exe、图标、Claude 锁定脚本
附件-程序与开机脚本\pc\Claude断线保护.exe   网段封锁开关（.NET，30 KB）
附件-程序与开机脚本\android\       surf 模块的 service.d 脚本
附件-程序与开机脚本\            （apk / zip 不放仓库，运行时下载到这里）
自检面板.html                       部署后自检
分流白名单.txt                      走直连的域名/IP 清单
说明-先看这个.md                    人看的说明
给AI看的说明.md                     给 AI 看的说明（含排错与约束）
```

## 断线保护

三端口径一致：**代理在，隧道兜住；代理停，防火墙兜住**。

| 端 | 机制 | 放的 | 拦的 |
|---|---|---|---|
| 电脑（Surfing Win） | Windows 防火墙 `KS-Claude-GLOBAL` / `-V6` | 全部（出站默认放行） | `160.79.104.0/21`、`35.190.46.17`、`2607:6bc0::/32` |
| Android | iptables `KS_OUT` / `KS_OUT6` | lo、TPROXY 标记 `0x1000000` | 同上，tcp + udp |
| WSL | iptables `CLAUDE_GUARD` / `CLAUDE_NETLOCK` | lo、宿主 7897、mihomo DNS | 同上 + 出站只留代理这一条路 |

Windows 侧由 `Claude断线保护.exe` 开关，它只建两条网段规则；
部署第二步会把工具和图标放到 `C:\ClaudeLock\`，并在桌面自动生成两个快捷方式：
`Claude断线保护`（打开开关工具）和 `代理面板`（直接开 `http://127.0.0.1:9090/ui/`）；
`ClaudeLockGuard` 计划任务负责按实际安装路径补进程级规则（会自动跟随 Claude 升级）。

## 关于 GLOBAL 组

面板里会看到一个 `GLOBAL` 组，它**不是配置里写的**，是 mihomo 内核内置的保留组（selector，成员是全部节点）。
配置文件里没有它，也删不掉。

`mode: rule` 下它**不参与分流** —— 真正决定走向的是 `出口-VPS` 和 `高速-机场` 两个组。
所以它在面板里停在 `DIRECT` 是正常的，不用管、不用切。
只有把模式切成 `global` 时它才会接管全部流量。

配置模板里已经在这段加了同样的注释，免得以后看到又疑惑一次。

## 关于控制器端口

`external-controller` 不带 `secret`，浏览器直接打开 `http://127.0.0.1:9090/ui/` 即可。

- 电脑端绑 `127.0.0.1`，只有本机能访问
- 手机端绑 `0.0.0.0`，sur 磁贴和手机浏览器都能开；同局域网的人也能开，注意场合

## 注意

- 本包不含任何服务器私钥、UUID、密码，`.env` 是空模板，部署时才生成
- 机场订阅请自己放进 `机场订阅-放这里\`，仓库里不附带任何订阅
- 部署脚本会改服务器 sshd 配置（关闭密码登录），跑之前确认公钥已就位
- 出问题回滚：服务器 `systemctl stop sing-box`，电脑/手机换回旧 config 重启内核

## 实测数据（2026-12）

| 项 | 值 |
|---|---|
| 出口 IP | <你的VPS_IP>（日本东京 AS979） |
| Cloudflare 识别 | `colo=NRT` `loc=JP` |
| VPS 下行 | 15.7 MB/s（15 Mbps 上行套餐实测；换套餐不用改配置） |
| `claude.ai` | 403（走 VPS，0.48 s） |
| `api.anthropic.com` | 404（走 VPS，0.48 s） |
| `gchat.qpic.cn` | 200 ms 直连（QQ 图片不再绕 VPS） |
| 机场延迟 | 4 节点 93–153 ms |

## 最近修过的东西

- 纯 VPS 模式自动剔除指向 `高速-机场` 的规则，212 → 137 条（`USE_AIRPORT` 改回 1 自动复原）
- 三份 tpl 的 `VPS-链路` 补上 `udp: true`，Telegram 语音才能真正走 VPS
- 删除 PC 模板里残留的米哈游 `PROCESS-NAME` 直连（域名已在 `rule-set:cn`）
- `secret` 置空，解决浏览器和 surf 磁贴的 `{"message":"Unauthorized"}`
- `NETWORK,udp` 兜底从 5.7 挪到 `MATCH` 之前，Telegram 语音、游戏联机不再被无差别掐死
- Telegram 语音的 UDP 单独走 VPS（3.95），普通消息与媒体仍走机场
- 阻断 WebRTC STUN（3.96），Edge 不再把机场 IP 漏给检测页
- Google 账号 / Play / GMS 补齐到 11 个域名统一走 VPS，修复 Play 提示「没有网络」
- 更新包（`downloads.claude.ai` / `storage.googleapis.com`）走机场，不占 VPS 上行
- 删除 QQ / 微信图片 CDN 直连（20 条，`rule-set:cn` 已覆盖，删了仍直连）
- `proxy-server-nameserver` 增加 `https://1.1.1.1/dns-query` 作为备份
- `IP-CIDR6` 从 `2607:6bc0::/32` 收紧到 `/48`（Anthropic AS399358 实际分配）
- TUN `mtu` 1500 → 1420，避开家宽 PPPoE 分片
- 机场 server 从写死 IP 改成域名（`<节点域名>`），换 IP 自动跟随
