#!/system/bin/sh
# 全局 Claude 锁：任何程序直连 Anthropic 网段一律 DROP
# 放行：lo + TPROXY 已接管流量（mark 0x1000000）
# 幂等：先清空所有 OUTPUT 引用与旧链，再重建，重复执行不会叠加
V4="160.79.104.0/21 35.190.46.17/32"
V6="2607:6bc0::/32"
build() {
  local cmd="$1" chain="$2"; shift 2
  # 1) 摘掉 OUTPUT 上所有指向本链的跳转
  while $cmd -w -D OUTPUT -j "$chain" 2>/dev/null; do :; done
  # 2) 清空并删除旧链
  $cmd -w -F "$chain" 2>/dev/null
  $cmd -w -X "$chain" 2>/dev/null
  # 3) 重建
  $cmd -w -N "$chain" 2>/dev/null
  $cmd -w -A "$chain" -o lo -j ACCEPT
  # TPROXY 接管过的连接：放行，否则会把经隧道出去的 Claude 流量自己丢掉
  $cmd -w -A "$chain" -m mark --mark 0x1000000/0x1000000 -j ACCEPT
  for r in "$@"; do
    $cmd -w -A "$chain" -p tcp -d "$r" -j DROP
    $cmd -w -A "$chain" -p udp -d "$r" -j DROP
  done
  $cmd -w -A "$chain" -j RETURN
  # 4) 只挂一次，且排在 OUTPUT 最前
  $cmd -w -I OUTPUT 1 -j "$chain"
}
build iptables KS_OUT $V4
build ip6tables KS_OUT6 $V6

# ---------- 全局 IPv6 出站封锁 ----------
# 原因：WebRTC 的 STUN 会通过 IPv6 探测到本机公网 IPv6（移动数据下发的是中国段），
#      即使 IPv4 出口是 VPS，检测页仍会看到真实地址。
#      封掉 IPv6 出站后浏览器只拿到 IPv4 候选（VPS 出口），不再泄露。
# 保留：lo（本地回环，含被 nat 重定向到 1053 的 DNS）与 fe80::/10（链路本地）
# 幂等：重复执行不会叠加
block_v6_egress() {
  while ip6tables -w -D OUTPUT -o lo -j ACCEPT 2>/dev/null; do :; done
  while ip6tables -w -D OUTPUT -d fe80::/10 -j ACCEPT 2>/dev/null; do :; done
  # 只删自己那条（-d ::/0 明确限定，避免误删系统规则）
  while ip6tables -w -D OUTPUT -d ::/0 -j DROP 2>/dev/null; do :; done
  ip6tables -w -I OUTPUT 1 -o lo -j ACCEPT
  ip6tables -w -I OUTPUT 2 -d fe80::/10 -j ACCEPT
  ip6tables -w -I OUTPUT 3 -d ::/0 -j DROP
}
block_v6_egress

echo "global claude block (v4+v6, tproxy-mark allowed, idempotent) applied"
echo "ipv6 egress blocked (lo + fe80 kept)"
