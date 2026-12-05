#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成 mihomo 配置。

  python 内部脚本-不用动/build.py --target pc --out D:\\SurfingWin\\config\\config.yaml
  python 内部脚本-不用动/build.py --target android --out ./config.yaml

机场筛选逻辑：
  1. 解析订阅里每个节点的 server（域名会做 DNS 解析成 IP）
  2. 批量查 GeoIP，得到国家代码
  3. 只保留与 VPS 同国家的节点
  4. 同国家一个都没有 -> 全部测 TCP 延迟，取最快的 N 个
  5. 统一改名 机场1..N

airports 为空 -> 生成「无机场版」：高速-机场 组退化为只含 VPS-链路 的 select。
"""
import argparse
import io
import ipaddress
import json
import os
import re
import socket
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor

try:
    import yaml
except ImportError:
    sys.exit("需要 pyyaml：python -m pip install pyyaml")

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:  # noqa: BLE001
    pass

PKG = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AIRPORT_DIR = os.path.join(PKG, "机场订阅-放这里")
CACHE_PATH = os.path.join(PKG, "_geoip-cache.json")

INFO_PATTERN = re.compile(
    r"剩余流量|剩余|距离|到期|官网|过期|套餐|重置|Expire|expire|Traffic|traffic|客服|群组|订阅",
    re.IGNORECASE,
)
NODE_TYPES = {"vless", "vmess", "trojan", "ss", "shadowsocks", "hysteria", "hysteria2",
              "tuic", "socks5", "http", "wireguard", "anytls"}
NEAR_MAP = {
    "JP": ["JP", "HK", "TW", "KR", "SG"],
    "HK": ["HK", "TW", "JP", "SG", "KR"],
    "TW": ["TW", "HK", "JP", "SG", "KR"],
    "SG": ["SG", "HK", "TW", "JP", "KR"],
    "KR": ["KR", "JP", "HK", "TW", "SG"],
    "US": ["US", "CA"],
    "GB": ["GB", "DE", "NL", "FR"],
    "DE": ["DE", "NL", "GB", "FR"],
}
GEO_API = "http://ip-api.com/batch?fields=status,countryCode,country,query"


def read_env(*names):
    out = {}
    for name in names:
        path = os.path.join(PKG, name)
        if not os.path.exists(path):
            continue
        with io.open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                out[key.strip()] = value.strip()
    return out


# ---------------- GeoIP ----------------
def load_cache():
    try:
        with io.open(CACHE_PATH, encoding="utf-8") as fh:
            return json.load(fh)
    except Exception:  # noqa: BLE001
        return {}


def save_cache(cache):
    try:
        with io.open(CACHE_PATH, "w", encoding="utf-8") as fh:
            json.dump(cache, fh, ensure_ascii=False, indent=0)
    except Exception:  # noqa: BLE001
        pass


def resolve_ip(server):
    """IP 原样返回；域名用 DoH 解析真实 A 记录（本地 getaddrinfo 会被 fake-ip 污染）。"""
    try:
        ipaddress.ip_address(server)
        return server
    except ValueError:
        pass
    for url in (
        "https://dns.google/resolve?name={}&type=A",
        "https://1.1.1.1/dns-query?name={}&type=A",
    ):
        try:
            req = urllib.request.Request(
                url.format(server),
                headers={"accept": "application/dns-json", "User-Agent": "deploy-tool"},
            )
            with urllib.request.urlopen(req, timeout=8) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            for ans in data.get("Answer") or []:
                if ans.get("type") == 1 and ans.get("data"):
                    return ans["data"]
        except Exception:  # noqa: BLE001
            continue
    return None


def geo_batch(ips, cache, timeout=20):
    """批量查国家，返回 {ip: (cc, country)}。分批 + 重试，带本地缓存。"""
    result = {}
    todo = []
    for ip in ips:
        if ip in cache:
            result[ip] = tuple(cache[ip])
        elif ip not in todo:
            todo.append(ip)
    for start in range(0, len(todo), 25):
        chunk = todo[start:start + 25]
        rows = None
        for attempt in (1, 2):
            try:
                body = json.dumps([{"query": ip} for ip in chunk]).encode()
                req = urllib.request.Request(
                    GEO_API, data=body,
                    headers={"Content-Type": "application/json", "User-Agent": "deploy-tool"},
                )
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    rows = json.loads(resp.read().decode("utf-8"))
                break
            except Exception as exc:  # noqa: BLE001
                if attempt == 2:
                    print(f"[warn] GeoIP 查询失败：{exc}", file=sys.stderr)
                else:
                    import time as _t; _t.sleep(1)
        for row in rows or []:
            if row.get("status") == "success":
                ip = row.get("query")
                cc = row.get("countryCode") or "??"
                result[ip] = (cc, row.get("country") or "?")
                cache[ip] = [cc, row.get("country") or "?"]
    save_cache(cache)
    return result


def tcp_latency(server, port, tries=2, timeout=2.0):
    best = None
    for _ in range(tries):
        try:
            import time
            t0 = time.perf_counter()
            sock = socket.create_connection((server, int(port)), timeout=timeout)
            sock.close()
            ms = (time.perf_counter() - t0) * 1000
            best = ms if best is None else min(best, ms)
        except Exception:  # noqa: BLE001
            continue
    return best


# ---------------- 订阅 ----------------
def load_airports():
    nodes, sources = [], []
    if not os.path.isdir(AIRPORT_DIR):
        return nodes, sources
    for fn in sorted(os.listdir(AIRPORT_DIR)):
        if not fn.lower().endswith((".yaml", ".yml")):
            continue
        path = os.path.join(AIRPORT_DIR, fn)
        try:
            with io.open(path, encoding="utf-8") as fh:
                doc = yaml.safe_load(fh)
        except Exception as exc:  # noqa: BLE001
            print(f"[warn] 跳过 {fn}: {exc}", file=sys.stderr)
            continue
        if not isinstance(doc, dict):
            continue
        picked = 0
        for proxy in doc.get("proxies") or []:
            if not isinstance(proxy, dict):
                continue
            if INFO_PATTERN.search(str(proxy.get("name", ""))):
                continue
            if str(proxy.get("type", "")).lower() not in NODE_TYPES:
                continue
            if not proxy.get("server") or not proxy.get("port"):
                continue
            item = dict(proxy)
            item["_origin"] = str(proxy.get("name", "?"))
            nodes.append(item)
            picked += 1
        sources.append(f"{fn}({picked})")
        print(f"[airport] {fn}: {picked} 个节点")
    return nodes, sources


def pick_nodes(nodes, env):
    """按 VPS 所在国家筛选；没有同地区就按延迟取最快。返回 (选中的 nodes, 说明)。"""
    if not nodes:
        return [], "无订阅"

    same_country = str(env.get("AIRPORT_SAME_COUNTRY") or "1").strip() not in ("0", "false", "no")
    fallback_top = int(env.get("AIRPORT_FALLBACK_TOP") or 3)
    server_ip = env.get("SERVER_IP", "")
    cache = load_cache()

    target_cc = (env.get("AIRPORT_COUNTRY") or "").strip().upper()
    if not target_cc and server_ip:
        info = geo_batch([server_ip], cache).get(server_ip)
        if info:
            target_cc = info[0]
            print(f"[vps] 服务器 {server_ip} 地区 {info[0]} ({info[1]})")
    if not target_cc:
        print("[warn] 查不到 VPS 地区，跳过同地区筛选，按延迟取最快")
        same_country = False

    # 解析（并发 DoH）+ 查国家
    ip_of = {}
    with ThreadPoolExecutor(max_workers=8) as pool:
        futs = {id(n): pool.submit(resolve_ip, str(n["server"])) for n in nodes}
        for node in nodes:
            ip_of[id(node)] = futs[id(node)].result()
    ips = [ip for ip in ip_of.values() if ip]
    geo = geo_batch(ips, cache) if ips else {}

    for node in nodes:
        ip = ip_of.get(id(node))
        cc = geo.get(ip, ("??", "?"))[0] if ip else "??"
        node["_cc"] = cc

    if same_country:
        hits = [n for n in nodes if n.get("_cc") == target_cc]
        print(f"[geo] 同地区({target_cc}) 命中 {len(hits)} / {len(nodes)}")
        if hits:
            return hits, f"同地区 {target_cc}"
        print(f"[geo] 没有 {target_cc} 节点，改用延迟排序")

    # 本地 TCP 握手会被 TUN 接管（都返回 ~1ms），测不出真实延迟；
    # 改为按地理邻近挑，剩下的交给 fallback 组运行时择优。
    keep = int(env.get("AIRPORT_FALLBACK_TOP") or 8)
    label = target_cc or "目标地区"
    near = NEAR_MAP.get(target_cc, [])
    nearby = [n for n in nodes if n.get("_cc") in near]
    if nearby:
        picked = nearby[:keep]
        print(f"[airport] 无 {label} 节点，优先邻近地区 {nearby[0]['_cc']} 等，取 {len(picked)} 个")
        return picked, f"邻近地区 {len(picked)} 个"
    picked = nodes[:keep]
    print(f"[airport] 无 {label} 也无邻近地区，取前 {len(picked)} 个，交给 fallback")
    return picked, f"取前 {len(picked)} 个"


def dump_proxies(nodes):
    if not nodes:
        return ""
    clean = []
    for n in nodes:
        node = {k: v for k, v in n.items() if not k.startswith("_")}
        clean.append(node)
    text = yaml.safe_dump(clean, allow_unicode=True, sort_keys=False,
                          default_flow_style=False, width=4096)
    return "".join("  " + line + "\n" for line in text.splitlines())


def dump_group(nodes):
    if nodes:
        lines = ['  - name: "高速-机场"', "    type: fallback", "    proxies:"]
        lines += [f'      - "机场{i}"' for i in range(1, len(nodes) + 1)]
        lines.append('      - "VPS-链路"')
        lines += ['    url: "http://www.gstatic.com/generate_204"',
                  "    interval: 60", "    timeout: 5000", "    lazy: true"]
    else:
        lines = ['  - name: "高速-机场"', "    type: select", "    proxies:",
                 '      - "VPS-链路"']
    return "\n".join(lines) + "\n"


# ---- 纯 VPS 模式：剔除指向机场的规则 ----
def strip_airport_rules(text):
    """把出口是「高速-机场」的规则行去掉。

    纯 VPS 模式下 高速-机场 组只含 VPS-链路，这些规则与 MATCH,出口-VPS
    效果完全相同；去掉后规则表更短，分流语义只剩「直连 / 拦截 / VPS」三类。
    """
    out = []
    for line in text.splitlines():
        st = line.strip()
        if st.startswith("- "):
            parts = [p.strip() for p in st[2:].split(",")]
            if parts and parts[-1] in ("no-resolve", "src"):
                parts = parts[:-1]
            if parts and parts[-1] == "高速-机场":
                continue
        out.append(line)
    return "\n".join(out) + "\n"


def render(target, env):
    tpl_path = os.path.join(PKG, "配置模板", f"config-{target}.yaml.tpl")
    with io.open(tpl_path, encoding="utf-8") as fh:
        text = fh.read()

    use_airport = str(env.get("USE_AIRPORT", "1")).strip().lower() not in ("0", "false", "no", "off")
    if use_airport:
        raw_nodes, _ = load_airports()
    else:
        raw_nodes = []
        print("[airport] USE_AIRPORT=0，强制不使用机场，全部流量走 VPS")
    nodes, reason = pick_nodes(raw_nodes, env)
    for idx, node in enumerate(nodes, 1):
        node["name"] = f"机场{idx}"
    if nodes:
        print(f"[airport] 采用 {len(nodes)} 个（{reason}）")
    else:
        print("[airport] 无机场，高速-机场 -> VPS-链路")

    mapping = {
        "__SERVER_IP__": env.get("SERVER_IP", ""),
        "__VLESS_PORT__": env.get("VLESS_PORT") or "8443",
        "__UUID__": env.get("UUID", ""),
        "__PUBLIC_KEY__": env.get("REALITY_PUBLIC_KEY", ""),
        "__SHORT_ID__": env.get("SHORT_ID", ""),
        "__SNI__": env.get("SNI") or "www.microsoft.com",
    }
    missing = [k for k, v in mapping.items() if not v]
    if missing:
        sys.exit("缺少参数：" + ", ".join(missing) + "（检查 00-先填这个 或 01-服务器参数）")

    for key, value in mapping.items():
        text = text.replace(key, value)
    text = text.replace("__AIRPORT_PROXIES__\n", dump_proxies(nodes))
    text = text.replace("__AIRPORT_GROUP__\n", dump_group(nodes))

    leftover = re.findall(r"__[A-Z_]+__", text)
    if leftover:
        sys.exit("模板仍有未替换占位符：" + ", ".join(sorted(set(leftover))))

    doc = yaml.safe_load(text)
    names = [p.get("name") for p in doc.get("proxies") or []]
    groups = [g.get("name") for g in doc.get("proxy-groups") or []]
    if "VPS-链路" not in names or "出口-VPS" not in groups or "高速-机场" not in groups:
        sys.exit(f"结构不对：proxies={names} groups={groups}")
    print(f"[ok] proxies={len(names)} groups={len(groups)} rules={len(doc.get('rules') or [])}")
    if not nodes:
        text = strip_airport_rules(text)
        print("[airport] 纯 VPS：已剔除指向 高速-机场 的规则")
    return text


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--target", choices=["pc", "android", "flclash"])
    parser.add_argument("--out")
    parser.add_argument("--airport-only", action="store_true", help="只检查机场订阅，不生成配置")
    args = parser.parse_args()

    env = read_env("00-先填这个-服务器地址和密码.env", "01-服务器参数-自动生成勿改.env")

    if args.airport_only:
        nodes, _ = load_airports()
        if not nodes:
            print("[airport] 无订阅（机场订阅-放这里 里没有 yaml）")
            return
        picked, reason = pick_nodes(nodes, env)
        print(f"[airport] 总结：共 {len(nodes)} 个可用节点，采用 {len(picked)} 个（{reason}）")
        for i, n in enumerate(picked, 1):
            print(f"  机场{i} <- {n.get('_origin','?')}  [{n.get('_cc','??')}]  {n.get('server')}")
        return

    if not args.target or not args.out:
        parser.error("--target 和 --out 必填（或用 --airport-only）")
    text = render(args.target, env)
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with io.open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print(f"[write] {out}  {len(text)} bytes")


if __name__ == "__main__":
    main()
