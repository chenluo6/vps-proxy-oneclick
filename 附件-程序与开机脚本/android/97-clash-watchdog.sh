#!/system/bin/sh
# 97-clash-watchdog.sh —— Surfing 内核守护 + 断线保护兜底
# 原则：fail-closed。内核一掉，先把 TPROXY 整套拆掉，让 KS_OUT 的 DROP 成为唯一裁决，
#       然后再尝试拉起内核；拉起成功才重新装 TPROXY。
# 快检 20s，健康检查（出口 IP）600s。
# 暂停开关：touch /data/adb/box_bll/watchdog.off
BOX=/data/adb/box_bll
SVC=$BOX/scripts/box.service
IPT=$BOX/scripts/box.iptables
KS=/data/adb/service.d/99-killswitch.sh
LOG=$BOX/clash/log/watchdog.log
PIDF=$BOX/run/watchdog.pid
OFF=$BOX/watchdog.off
CHECK=20
HEALTH=600

log() {
  echo "$(date '+%F %T') $*" >> "$LOG"
  if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 262144 ]; then
    tail -2000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
}

# 拆 TPROXY：没有 mark、没有 ip rule，KS_OUT 的 DROP 才会 100% 命中
guard_off() {
  A=disable; sh "$IPT" $A >/dev/null 2>&1
  sh "$KS" >/dev/null 2>&1
  log "guard_off: tproxy removed, claude DROP is now the only verdict (fail-closed)"
}

# 内核回来了，重新装 TPROXY 并让标记放行生效
guard_on() {
  B=enable; sh "$IPT" $B >/dev/null 2>&1
  sh "$KS" >/dev/null 2>&1
  log "guard_on: tproxy restored, claude lock reapplied"
}

main_loop() {
  while [ "$(getprop sys.boot_completed)" != "1" ]; do sleep 5; done
  sleep 20
  log "watchdog start pid=$$"
  last_health=0
  fail=0
  while true; do
    [ -f "$OFF" ] && { log "disabled flag found, exit"; rm -f "$PIDF"; exit 0; }

    pid="$(pidof clash 2>/dev/null)"
    if [ -z "$pid" ]; then
      [ -f /data/adb/modules/Surfing/disable ] && { log "WARN module disable flag found, removing"; rm -f /data/adb/modules/Surfing/disable; }
      log "ALERT clash down -> fail-closed first, then restart"
      guard_off
      sleep 3
      C=start; sh "$SVC" $C >/dev/null 2>&1
      sleep 10
      if [ -n "$(pidof clash 2>/dev/null)" ]; then
        fail=0
        log "restart OK pid=$(pidof clash)"
        guard_on
      else
        fail=$((fail+1))
        log "restart FAILED (attempt $fail) - still fail-closed"
        sleep 20
      fi
    else
      fail=0
      if ! iptables -t mangle -S OUTPUT 2>/dev/null | grep -q BOX_LOCAL; then
        log "ALERT tproxy missing while clash alive -> reapply"
        guard_on
      fi
      now=$(date +%s)
      if [ $((now - last_health)) -ge $HEALTH ]; then
        last_health=$now
        EXPECT="$(awk '/name: "VPS-链路"/{f=1} f&&/server:/{print $2; exit}' "$BOX/clash/config.yaml" 2>/dev/null)"
        ip="$(curl -s -m 8 https://api.ipify.org 2>/dev/null)"
        if [ -n "$EXPECT" ] && [ "$ip" = "$EXPECT" ]; then log "health OK exit=$ip"; else log "WARN exit ip=[$ip] expected [$EXPECT]"; fi
      fi
    fi
    sleep $CHECK
  done
}

[ -f "$OFF" ] && { log "watchdog disabled by $OFF, skip"; exit 0; }
if [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF" 2>/dev/null)" 2>/dev/null; then
  log "watchdog already running pid=$(cat "$PIDF")"
  exit 0
fi

( main_loop ) &
echo $! > "$PIDF"
exit 0
