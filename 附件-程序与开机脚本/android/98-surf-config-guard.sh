#!/system/bin/sh
# Surfing 守护 v3
# 1) 在模块启动前修正 box.config（本脚本按字母序先于 Surfing_service.sh 执行）
# 2) 开机后校验 TPROXY 规则，缺失则重装（带重试）
CFG=/data/adb/box_bll/clash/config.yaml
KEEP=/data/adb/box_bll/clash/config.our.yaml
BOXCFG=/data/adb/box_bll/scripts/box.config
SVC=/data/adb/box_bll/scripts/box.service
IPT=/data/adb/box_bll/scripts/box.iptables
LOG=/data/adb/box_bll/clash/log/config-guard.log

fix_cfg() {
  changed=0
  grep -q '^proxy_mode="blacklist"' "$BOXCFG" || { sed -i 's/^proxy_mode=.*/proxy_mode="blacklist"/' "$BOXCFG"; changed=1; }
  grep -q '^proxy_method="TPROXY"' "$BOXCFG" || { sed -i 's/^proxy_method=.*/proxy_method="TPROXY"/' "$BOXCFG"; changed=1; }
  grep -q '^ipv6="enable"' "$BOXCFG" || { sed -i 's/^ipv6=.*/ipv6="enable"/' "$BOXCFG"; changed=1; }
  grep -q '^enable_ssid_filter="false"' "$BOXCFG" || { sed -i 's/^enable_ssid_filter=.*/enable_ssid_filter="false"/' "$BOXCFG"; changed=1; }
  [ "$changed" = "1" ] && echo "$(date) box.config fixed (early)" >> "$LOG"
}

fix_cfg() 2>/dev/null || true

# 等待开机与模块启动
while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 2; done
sleep 90

# 配置被覆写则还原
if [ -f "$KEEP" ] && ! grep -q 'claude.ai' "$CFG" 2>/dev/null; then
  cp "$CFG" "$CFG.overwritten.$(date +%s)" 2>/dev/null
  cp "$KEEP" "$CFG"; chown root:root "$CFG"; chmod 644 "$CFG"
  echo "$(date) config restored" >> "$LOG"
fi

fix_cfg 2>/dev/null || true

# 规则校验与重装（最多 3 次）
i=0
while [ "$i" -lt 3 ]; do
  if iptables -t mangle -S OUTPUT 2>/dev/null | grep -q BOX_LOCAL; then
    echo "$(date) tproxy ok (try $i)" >> "$LOG"
    break
  fi
  echo "$(date) tproxy missing, reapplying (try $i)" >> "$LOG"
  A=stop;     sh "$SVC" $A >/dev/null 2>&1
  B=enable;   sh "$IPT" $B >/dev/null 2>&1
  C=start;    sh "$SVC" $C >/dev/null 2>&1
  sleep 8
  i=$((i+1))
done