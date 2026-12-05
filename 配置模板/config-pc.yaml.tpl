# ==========================================================
# PC 日常：Claude 走 VPS，下载走机场
# 结构：本地 -> 自建 VPS __SERVER_IP__（Claude/普通流量）
#            -> Kitty 日本节点（下载/游戏/GitHub/Telegram）
# ==========================================================

mixed-port: 7897
allow-lan: true
lan-allowed-ips:
  - 127.0.0.1/32
  - ::1/128
  - 172.16.0.0/12
mode: rule
external-controller: 127.0.0.1:9090
external-ui: "./webroot/Zash"
secret: ""  # 本机控制器不带密钥，直接打开 127.0.0.1:9090 即可
log-level: warning
ipv6: false
tcp-concurrent: true
unified-delay: true
keep-alive-idle: 600
keep-alive-interval: 600
global-ua: ""

tun:
  enable: true
  stack: mixed
  auto-route: true
  auto-detect-interface: true
  strict-route: true
  mtu: 1420
  dns-hijack:
    - any:53
    - tcp://any:53

dns:
  enable: true
  ipv6: false
  listen: 127.0.0.1:1053
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  cache-algorithm: arc
  prefer-h3: false
  respect-rules: true
  use-system-hosts: false
  default-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  proxy-server-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  nameserver:
    - https://1.1.1.1/dns-query#出口-VPS
    - https://8.8.8.8/dns-query#出口-VPS
  nameserver-policy:
    "rule-set:cn":
      - https://doh.pub/dns-query
      - https://dns.alidns.com/dns-query
    "+.bilibili.com":
      - https://doh.pub/dns-query
    "+.biliapi.net":
      - https://doh.pub/dns-query
    "+.qpic.cn":
      - https://doh.pub/dns-query
    "+.gtimg.cn":
      - https://doh.pub/dns-query
    "+.qlogo.cn":
      - https://doh.pub/dns-query
    "+.hdslb.com":
      - https://doh.pub/dns-query
    "+.bilivideo.com":
      - https://doh.pub/dns-query
    "+.bilivideo.cn":
      - https://doh.pub/dns-query
    "+.anthropic.com":
      - https://1.1.1.1/dns-query#出口-VPS
    "+.claude.ai":
      - https://1.1.1.1/dns-query#出口-VPS
    "+.claude.com":
      - https://1.1.1.1/dns-query#出口-VPS
    "+.claudeusercontent.com":
      - https://1.1.1.1/dns-query#出口-VPS
    "+.anthropicusercontent.com":
      - https://1.1.1.1/dns-query#出口-VPS
  fake-ip-filter:
    - '*.lan'
    - '*.local'
    - '*.direct'
    - '*.localhost'
    - 'time.*.com'
    - 'ntp.*.com'
    - 'time.*.gov'
    - 'time.*.apple.com'
    - 'time.windows.com'
    - 'time.nist.gov'
    - '+.pool.ntp.org'
    - '*.msftconnecttest.com'
    - '*.msftncsi.com'
    - 'localhost.ptlogin2.qq.com'
    - '+.qpic.cn'
    - '+.gtimg.cn'
    - '+.qlogo.cn'
    - '+.myqcloud.com'
    - '*.cmpassport.com'
    - '*.mcdn.bilivideo.cn'
    - '*.battlenet.com.cn'
    - '+.wotgame.cn'
    - '+.wggames.cn'
    - '+.wowsgame.cn'
    - 'id6.me'
    - 'lens.l.google.com'
    - 'captive.apple.com'
    - 'connectivitycheck.gstatic.com'

sniffer:
  enable: true
  force-dns-mapping: true
  override-destination: true
  parse-pure-ip: true
  skip-domain:
    - Mijia Cloud
    - +.push.apple.com
    - +.apple.com
    - +.stun.*.*
  sniff:
    HTTP:
      override-destination: true
      ports:
        - 80
        - 8080-8880
    QUIC:
      ports:
        - 443
        - 8443
    TLS:
      ports:
        - 443
        - 8443
rule-providers:
  private:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/private.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/private.mrs
  category-ads-all:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/category-ads-all.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/category-ads-all.mrs
  awavenue-ads:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/awavenue-ads.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs
  overseas-ai:
    behavior: classical
    format: text
    interval: 86400
    path: ./ruleset/overseas-ai.list
    type: http
    url: https://cdn.jsdelivr.net/gh/viewer12/OverseasAI.list@main/rule/Clash/OverseasAI/OverseasAI.list
  cn:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/cn.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/cn.mrs
  cn-ip:
    behavior: ipcidr
    format: mrs
    interval: 86400
    path: ./ruleset/cn-ip.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geoip/cn.mrs
  apple-cn:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/apple-cn.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/apple-cn.mrs
  microsoft@cn:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/microsoft@cn.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/microsoft@cn.mrs
  steam@cn:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/steam@cn.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/steam@cn.mrs
  google:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/google.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/google.mrs
  tiktok:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/tiktok.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/tiktok.mrs
  steam:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/steam.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/steam.mrs
  epicgames:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/epicgames.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/epicgames.mrs
  huggingface:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/huggingface.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/huggingface.mrs
  youtube:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/youtube.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/youtube.mrs
  netflix:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/netflix.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/netflix.mrs
  disney:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/disney.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/disney.mrs
  primevideo:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/primevideo.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/primevideo.mrs
  hulu:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/hulu.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/hulu.mrs
  hbo:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/hbo.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/hbo.mrs
  spotify:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/spotify.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/spotify.mrs
  twitch:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/twitch.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/twitch.mrs
  discord:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/discord.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/discord.mrs
  zoom:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/zoom.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/zoom.mrs
  whatsapp:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/whatsapp.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/whatsapp.mrs
  telegram:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/telegram.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/telegram.mrs
  github:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/github.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/github.mrs
  category-games:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/category-games.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/category-games.mrs
  category-speedtest:
    behavior: domain
    format: mrs
    interval: 86400
    path: ./ruleset/category-speedtest.mrs
    type: http
    url: https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/category-speedtest.mrs

proxies:
  - name: "VPS-链路"
    type: vless
    server: __SERVER_IP__
    port: __VLESS_PORT__
    uuid: "__UUID__"
    network: tcp
    udp: false
    tls: true
    flow: xtls-rprx-vision
    servername: "__SNI__"
    client-fingerprint: chrome
    reality-opts:
      public-key: "__PUBLIC_KEY__"
      short-id: "__SHORT_ID__"

__AIRPORT_PROXIES__

proxy-groups:
  # 注：GLOBAL 是 mihomo 内核内置的保留组，rule 模式下不参与分流。
  #     它不写在这里也会存在，也删不掉；面板里看到它停在 DIRECT 属正常，不用管。
  - name: "出口-VPS"
    type: select
    proxies:
      - "VPS-链路"

__AIRPORT_GROUP__

rules:
  # 1. 阻断可绕开代理的加密 DNS / WebRTC
  - DST-PORT,853,REJECT-DROP

  # 2. IP 检测站点强制走 VPS
  - DOMAIN-SUFFIX,ip.net.coffee,出口-VPS
  - DOMAIN-SUFFIX,ip.sb,出口-VPS
  - DOMAIN-SUFFIX,browserleaks.com,出口-VPS
  - DOMAIN-SUFFIX,ippure.com,出口-VPS
  # 2.1 检测页里的 Cloudflare 出口探针：固定走 VPS，避免机场节点返回失败
  - DOMAIN,www.cloudflare.com,出口-VPS
  - DOMAIN,cloudflare.com,出口-VPS
  - IP-CIDR,1.1.1.1/32,出口-VPS,no-resolve
  - IP-CIDR,1.0.0.1/32,出口-VPS,no-resolve

  # 3. 局域网 / 私有地址
  - RULE-SET,private,DIRECT
  # VPS 自身：管理通道（SSH）直连，重启 sing-box 时不会把自己的连接掐断
  - IP-CIDR,__SERVER_IP__/32,DIRECT,no-resolve
  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve
  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve
  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve
  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve
  - IP-CIDR,169.254.0.0/16,DIRECT,no-resolve
  - IP-CIDR,100.64.0.0/10,DIRECT,no-resolve

  # 3.9 Claude 全协议红线：Claude/Anthropic 一律只走 TCP，任何 UDP 直接丢弃
  #     放在域名分流之前，保证即使解析到真实 IP 也不会发出 QUIC/STUN
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,anthropic.com)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,claude.ai)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,claude.com)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,claudeusercontent.com)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,anthropicusercontent.com)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,statsig.com)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,statsigapi.net)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,featuregates.org)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,sentry.io)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,intercom.io)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,clau.de)),REJECT-DROP
  - AND,((NETWORK,udp),(DOMAIN-SUFFIX,ant.dev)),REJECT-DROP
  - AND,((NETWORK,udp),(IP-CIDR,160.79.104.0/21,no-resolve)),REJECT-DROP
  - AND,((NETWORK,udp),(IP-CIDR,35.190.46.17/32,no-resolve)),REJECT-DROP
  - AND,((NETWORK,udp),(IP-CIDR6,2607:6bc0::/48,no-resolve)),REJECT-DROP

  # 3.8 更新包与 Google 账号 / 支付
  #     更新包体积大（几十到几百 MB）：走机场，别占 VPS 那 15Mbps 上行
  #     账号与支付要 IP 一致：固定 VPS，避免 Play 风控因为 IP 跳变要求验证
  - DOMAIN,downloads.claude.ai,高速-机场
  - DOMAIN,storage.googleapis.com,高速-机场
  - DOMAIN,accounts.google.com,出口-VPS
  - DOMAIN,myaccount.google.com,出口-VPS
  - DOMAIN,pay.google.com,出口-VPS
  - DOMAIN,play.google.com,出口-VPS
  - DOMAIN,play.googleapis.com,出口-VPS
  - DOMAIN,android.clients.google.com,出口-VPS
  - DOMAIN,android.googleapis.com,出口-VPS
  - DOMAIN,mtalk.google.com,出口-VPS
  - DOMAIN,gcm-http.googleapis.com,出口-VPS
  - DOMAIN,gcm-xmpp.googleapis.com,出口-VPS
  - DOMAIN,firebaseinstallations.googleapis.com,出口-VPS

  # 3.95 Telegram 语音通话：UDP 走 VPS
  #      机场节点对 TG 的 UDP 转发不稳，通话会卡在"接続できません"；
  #      普通 TG 消息与媒体是 TCP，仍然走高速-机场，不受影响
  - AND,((NETWORK,udp),(IP-CIDR,91.108.0.0/16,no-resolve)),出口-VPS
  - AND,((NETWORK,udp),(IP-CIDR,149.154.160.0/20,no-resolve)),出口-VPS
  - AND,((NETWORK,udp),(IP-CIDR,91.105.192.0/23,no-resolve)),出口-VPS
  - AND,((NETWORK,udp),(IP-CIDR,185.76.151.0/24,no-resolve)),出口-VPS

  # 3.96 阻断 WebRTC 的 STUN：边缘浏览器会把 UDP 出口（机场 IP）漏给检测页
  #      标准 STUN 3478 / Google STUN 19302-19309；拦掉后浏览器拿不到候选地址，
  #      WebRTC 检测就显示「未检测到泄露」。网页版视频会议会因此不可用
  - AND,((NETWORK,udp),(DST-PORT,3478)),REJECT
  - AND,((NETWORK,udp),(DST-PORT,19302-19309)),REJECT

  # 4. Claude / Anthropic：最优先，固定 VPS
  - DOMAIN-SUFFIX,anthropic.com,出口-VPS
  - DOMAIN-SUFFIX,claude.ai,出口-VPS
  - DOMAIN-SUFFIX,claude.com,出口-VPS
  - DOMAIN-SUFFIX,claudeusercontent.com,出口-VPS
  - DOMAIN-SUFFIX,anthropicusercontent.com,出口-VPS
  - DOMAIN-SUFFIX,statsig.com,出口-VPS
  - DOMAIN-SUFFIX,statsigapi.net,出口-VPS
  - DOMAIN-SUFFIX,featuregates.org,出口-VPS
  - DOMAIN-SUFFIX,sentry.io,出口-VPS
  # Claude Code 运行时可能访问的其余 Anthropic 域名与 CDN
  - DOMAIN,servd-anthropic-website.b-cdn.net,出口-VPS
  - DOMAIN-SUFFIX,claude.dev,出口-VPS
  - DOMAIN-SUFFIX,claude.site,出口-VPS
  - DOMAIN-SUFFIX,claudemcpclient.com,出口-VPS
  - DOMAIN-SUFFIX,claudemcpcontent.com,出口-VPS
  - DOMAIN,checkout.stripe.com,出口-VPS
  - DOMAIN,js.stripe.com,出口-VPS
  - DOMAIN-SUFFIX,m.stripe.network,出口-VPS
  # Claude Code 域名大全补充（ip.net.coffee/claude/site.html）
  - DOMAIN-SUFFIX,clau.de,出口-VPS
  - DOMAIN,cdn.growthbook.io,出口-VPS
  - DOMAIN-SUFFIX,ant.dev,出口-VPS
  - DOMAIN,anthropic.com.cdn.cloudflare.net,出口-VPS
  - DOMAIN-SUFFIX,anthropic.auth0.com,出口-VPS
  - DOMAIN-SUFFIX,anthropic-com.ghost.io,出口-VPS
  - DOMAIN-SUFFIX,intercom.io,出口-VPS
  - DOMAIN-SUFFIX,intercomcdn.com,出口-VPS
  - DOMAIN,cdn.usefathom.com,出口-VPS
  - DOMAIN-SUFFIX,datadoghq.com,出口-VPS
  - DOMAIN-SUFFIX,datadog.com,出口-VPS
  - DOMAIN-SUFFIX,siftscience.com,出口-VPS
  - IP-CIDR,160.79.104.0/21,出口-VPS,no-resolve
  - IP-CIDR,35.190.46.17/32,出口-VPS,no-resolve
  - IP-CIDR6,2607:6bc0::/48,出口-VPS,no-resolve

  # 5. 其他 AI / OpenAI：VPS，不给机场
  - DOMAIN-SUFFIX,openai.com,出口-VPS
  - DOMAIN-SUFFIX,chatgpt.com,出口-VPS
  - RULE-SET,overseas-ai,出口-VPS

  # 4.5 游戏进程强制直连（仅 PC；放在 Claude 分流之后）
  - PROCESS-NAME,StarRail.exe,DIRECT
  - PROCESS-NAME,mhyprot2.exe,DIRECT
  - PROCESS-NAME,HYP.exe,DIRECT

  # 5.5 Google Play / 应用商店下载：走机场
  - DOMAIN-SUFFIX,dl.google.com,高速-机场
  - DOMAIN-SUFFIX,gvt1.com,高速-机场
  - DOMAIN-SUFFIX,gvt2.com,高速-机场
  - DOMAIN-SUFFIX,gvt3.com,高速-机场
  - DOMAIN-SUFFIX,ggpht.com,高速-机场
  - DOMAIN-SUFFIX,googleusercontent.com,高速-机场
  # 5.6 流媒体与语音：按规则集走机场，避免压 VPS
  - RULE-SET,youtube,高速-机场
  - RULE-SET,netflix,高速-机场
  - RULE-SET,disney,高速-机场
  - RULE-SET,primevideo,高速-机场
  - RULE-SET,hulu,高速-机场
  - RULE-SET,hbo,高速-机场
  - RULE-SET,spotify,高速-机场
  - RULE-SET,twitch,高速-机场
  - RULE-SET,discord,高速-机场
  - RULE-SET,zoom,高速-机场
  - RULE-SET,whatsapp,高速-机场
  - RULE-SET,telegram,高速-机场

  # 6. Google / TikTok：Google 全家统一走机场（登录态 IP 一致），TikTok 走 VPS
  - DOMAIN-SUFFIX,googleapis.cn,DIRECT
  - DOMAIN-SUFFIX,google.cn,出口-VPS
  - RULE-SET,google,高速-机场
  - RULE-SET,tiktok,出口-VPS

  # 7. 广告与追踪拦截
  - RULE-SET,awavenue-ads,REJECT
  - RULE-SET,category-ads-all,REJECT
  - DOMAIN-SUFFIX,trace.qq.com,REJECT
  - DOMAIN-SUFFIX,beacon.qq.com,REJECT
  - DOMAIN-SUFFIX,report.qq.com,REJECT
  - DOMAIN-SUFFIX,pingtas.qq.com,REJECT
  - DOMAIN-SUFFIX,pingtcss.qq.com,REJECT
  - DOMAIN-SUFFIX,stats.g.qq.com,REJECT
  - DOMAIN-SUFFIX,isdspeed.qq.com,REJECT
  - DOMAIN-SUFFIX,tp.linksgo.qq.com,REJECT
  - DOMAIN-SUFFIX,webpush.wx.qq.com,REJECT
  - DOMAIN-SUFFIX,mi.gdt.qq.com,REJECT
  - DOMAIN-SUFFIX,t.gdt.qq.com,REJECT
  - DOMAIN-SUFFIX,btrace.qq.com,REJECT
  - DOMAIN-SUFFIX,gdt.qq.com,REJECT
  - DOMAIN-SUFFIX,pgdt.gtimg.cn,REJECT
  - DOMAIN-SUFFIX,adsmind.gdtimg.com,REJECT

  # 7.5 QQ 音乐：全局走 VPS
  - DOMAIN-SUFFIX,y.qq.com,出口-VPS
  - DOMAIN-SUFFIX,qqmusic.qq.com,出口-VPS
  - DOMAIN-SUFFIX,music.qq.com,出口-VPS
  - DOMAIN-SUFFIX,aqqmusic.tc.qq.com,出口-VPS
  - DOMAIN-SUFFIX,qqmusic.tc.qq.com,出口-VPS
  - DOMAIN-SUFFIX,stream.qqmusic.qq.com,出口-VPS
  - DOMAIN-SUFFIX,dl.stream.qqmusic.qq.com,出口-VPS

  - DOMAIN-SUFFIX,gtimg.cn,DIRECT
  - DOMAIN-SUFFIX,gtimg.com,DIRECT
  - DOMAIN-SUFFIX,qlogo.cn,DIRECT
  - DOMAIN-SUFFIX,myqcloud.com,DIRECT
  - DOMAIN-SUFFIX,qcloud.com,DIRECT
  - DOMAIN-SUFFIX,tencent-cloud.net,DIRECT
  - DOMAIN-SUFFIX,tencentcloudapi.com,DIRECT
  - DOMAIN-SUFFIX,nt.qq.com.cn,DIRECT
  - DOMAIN-SUFFIX,qq.com.cn,DIRECT
  - DOMAIN-SUFFIX,url.cn,DIRECT
  - DOMAIN-SUFFIX,weixin.qq.com,DIRECT
  - DOMAIN-SUFFIX,wechat.com,DIRECT

  # 8. 国内直连（先于高速组）
  - DOMAIN-SUFFIX,bilibili.com,DIRECT
  - DOMAIN-SUFFIX,biliapi.net,DIRECT
  - DOMAIN-SUFFIX,biliapi.com,DIRECT
  - DOMAIN-SUFFIX,bilivideo.com,DIRECT
  - DOMAIN-SUFFIX,bilivideo.cn,DIRECT
  - DOMAIN-SUFFIX,hdslb.com,DIRECT
  - DOMAIN-SUFFIX,b23.tv,DIRECT
  - RULE-SET,steam@cn,DIRECT
  - RULE-SET,apple-cn,DIRECT
  - RULE-SET,microsoft@cn,DIRECT
  - RULE-SET,cn,DIRECT
  - RULE-SET,cn-ip,DIRECT,no-resolve

  # 9. 高速：GitHub / Telegram / 游戏与下载站，走机场
  - RULE-SET,github,高速-机场
  - RULE-SET,steam,高速-机场
  - RULE-SET,epicgames,高速-机场
  - RULE-SET,huggingface,高速-机场
  - RULE-SET,category-games,高速-机场
  - RULE-SET,category-speedtest,高速-机场
  - DOMAIN-SUFFIX,ghcr.io,高速-机场
  - DOMAIN-SUFFIX,battle.net,高速-机场
  - DOMAIN-SUFFIX,blizzard.com,高速-机场
  - DOMAIN-SUFFIX,ea.com,高速-机场
  - DOMAIN-SUFFIX,origin.com,高速-机场
  - DOMAIN-SUFFIX,ubisoft.com,高速-机场
  - DOMAIN-SUFFIX,uplay.com,高速-机场
  - DOMAIN-SUFFIX,rockstargames.com,高速-机场
  - DOMAIN-SUFFIX,riotgames.com,高速-机场
  - DOMAIN-SUFFIX,adobe.com,高速-机场
  - DOMAIN-SUFFIX,jetbrains.com,高速-机场
  - DOMAIN-SUFFIX,npmjs.org,高速-机场
  - DOMAIN-SUFFIX,npmjs.com,高速-机场
  - DOMAIN-SUFFIX,yarnpkg.com,高速-机场
  - DOMAIN-SUFFIX,pypi.org,高速-机场
  - DOMAIN-SUFFIX,pythonhosted.org,高速-机场
  - DOMAIN-SUFFIX,crates.io,高速-机场
  - DOMAIN-SUFFIX,rust-lang.org,高速-机场
  - DOMAIN-SUFFIX,nuget.org,高速-机场
  - DOMAIN-SUFFIX,gradle.org,高速-机场
  - DOMAIN-SUFFIX,docker.com,高速-机场
  - DOMAIN-SUFFIX,docker.io,高速-机场
  - DOMAIN-SUFFIX,quay.io,高速-机场
  - DOMAIN-SUFFIX,gcr.io,高速-机场
  - DOMAIN-SUFFIX,civitai.com,高速-机场
  - DOMAIN-SUFFIX,itch.io,高速-机场
  - DOMAIN-SUFFIX,gog.com,高速-机场
  - DOMAIN-SUFFIX,sourceforge.net,高速-机场
  - DOMAIN-SUFFIX,telegram.org,高速-机场
  - DOMAIN-SUFFIX,telegram.me,高速-机场
  - DOMAIN-SUFFIX,t.me,高速-机场
  - DOMAIN-SUFFIX,tdesktop.com,高速-机场
  - DOMAIN-SUFFIX,telegram-cdn.org,高速-机场
  - DOMAIN-SUFFIX,cdn-telegram.org,高速-机场
  - DOMAIN-SUFFIX,telesco.pe,高速-机场
  - DOMAIN-SUFFIX,tg.dev,高速-机场
  - IP-CIDR,91.108.4.0/22,高速-机场,no-resolve
  - IP-CIDR,91.108.8.0/22,高速-机场,no-resolve
  - IP-CIDR,91.108.12.0/22,高速-机场,no-resolve
  - IP-CIDR,91.108.16.0/22,高速-机场,no-resolve
  - IP-CIDR,91.108.20.0/22,高速-机场,no-resolve
  - IP-CIDR,91.108.56.0/22,高速-机场,no-resolve
  - IP-CIDR,91.105.192.0/23,高速-机场,no-resolve
  - IP-CIDR,149.154.160.0/20,高速-机场,no-resolve
  - IP-CIDR,185.76.151.0/24,高速-机场,no-resolve

  # 9.9 其余 UDP 一律拒绝（放在 MATCH 之前：前面的域名/IP 规则先匹配，
  #      Telegram 语音、游戏联机这类 UDP 才能正常走各自的出口；
  #      走到这里说明没有任何规则命中，才拒绝。Claude 的 UDP 在 3.9 已单独封锁）
  - NETWORK,udp,REJECT

  # 10. 兜底：其余全部走 VPS
  - MATCH,出口-VPS