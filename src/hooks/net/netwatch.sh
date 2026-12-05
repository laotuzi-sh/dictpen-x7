#!/bin/sh
# netwatch.sh - Wi-Fi 链路守护 v2（2026-11-27 按实测校准）
# 实测（同一张 1.13MB 照片 scp）：
#   <WIFI_SSID_5G> 5240MHz -63~-68dBm : 1.14 / 1.37 / 1.34 秒
#   <WIFI_SSID>    2457MHz -63~-69dBm : 9.69 秒
# 结论：5G 是唯一自动目标，2.4G 只做保命兜底。
# 策略：
#   1. 停在 2.4G 超 30 秒且 5G >= -75dBm -> 临时压住 2.4G 并切 5G；15 秒未成功自动回滚
#   2. 切 5G 成功后保持 2.4G disabled（厂商 wifi-manager 会试图改回 2.4G）
#   3. 连续 180 秒无 IP -> 放开全部网络并 reconnect，避免 5G 不可用时永久失联
#   4. 无 IP 60 秒先普通 reconnect（120 秒冷却）
#   5. SSID/IP 变化时重跑 netopt.sh；每 5 分钟记录链路质量
LOG=/userdisk/net/netwatch.log
PIDF=/userdisk/net/netwatch.pid
mkdir -p /userdisk/net

if [ -f "$PIDF" ]; then
  OLD=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$OLD" ] && [ "$OLD" != "$$" ] && kill -0 "$OLD" 2>/dev/null; then
    exit 0
  fi
fi
echo $$ > "$PIDF"
trap 'rm -f "$PIDF"' EXIT

LAST=""
WAS_UP=0
ON24_SINCE=0
LAST_SWITCH=0
DOWN_SINCE=0
LAST_RECONNECT=0
LAST_FALLBACK=0
LAST_STAT=0

log() { echo "[$(date '+%F %T')] $*" >> "$LOG"; }

# 从 2.4G 尝试切回 5G；失败则回滚到 2.4G，避免断网
try_5g() {
  SIG5="$1"
  log "switch 5G: hold 2.4G disabled, select id=2 (5G_sig=$SIG5)"
  wpa_cli -i wlan0 set_network 2 disabled 0 >> "$LOG" 2>&1
  wpa_cli -i wlan0 set_network 1 disabled 1 >> "$LOG" 2>&1
  wpa_cli -i wlan0 select_network 2 >> "$LOG" 2>&1
  ON24_SINCE=0
  i=0
  while [ "$i" -lt 3 ]; do
    sleep 5
    i=$((i + 1))
  done
  NOWSSID=$(wpa_cli -i wlan0 status 2>/dev/null | sed -n 's/^ssid=//p')
  if [ "$NOWSSID" = "<WIFI_SSID_5G>" ]; then
    log "switch 5G ok"
  else
    log "switch 5G failed (now=${NOWSSID:-none}), rollback 2.4G"
    wpa_cli -i wlan0 set_network 1 disabled 0 >> "$LOG" 2>&1
    wpa_cli -i wlan0 select_network 1 >> "$LOG" 2>&1
  fi
  LAST_SWITCH=$(date +%s)
}

while true; do
  NOW=$(date +%s)
  LINK=$(iw dev wlan0 link 2>/dev/null)
  SSID=$(echo "$LINK" | sed -n 's/.*SSID: //p')
  FREQ=$(echo "$LINK" | sed -n 's/.*freq: //p')
  SIG=$(echo "$LINK" | sed -n 's/.*signal: //p' | awk '{print $1}')
  IP=$(ip -4 -o addr show wlan0 2>/dev/null | awk '{print $4}' | head -1)
  CUR="$SSID|$IP"

  if [ -n "$IP" ]; then
    # 首次联网、SSID/IP 变化、以及断线后恢复都重跑 netopt
    if [ "$CUR" != "$LAST" ] || [ "$WAS_UP" = "0" ]; then
      if [ "$CUR" != "$LAST" ]; then TAG="change"; else TAG="reconnect"; fi
      log "$TAG -> $CUR freq=$FREQ sig=$SIG"
      sh /userdisk/net/netopt.sh
      LAST="$CUR"
    fi
    WAS_UP=1
  else
    WAS_UP=0
  fi

  # 5G 优先：停在家庭 2.4G 超 30 秒，且 5G 信号 >= -75 时切回
  if [ "$SSID" = "<WIFI_SSID>" ]; then
    [ "$ON24_SINCE" = "0" ] && ON24_SINCE=$NOW
    if [ $((NOW - ON24_SINCE)) -ge 30 ] && [ $((NOW - LAST_SWITCH)) -ge 300 ]; then
      SIG5=$(wpa_cli -i wlan0 scan_results 2>/dev/null | awk '$5=="<WIFI_SSID_5G>"{print $3}' | sort -n | tail -1)
      if [ -z "$SIG5" ]; then
        wpa_cli -i wlan0 scan >/dev/null 2>&1
        sleep 3
        SIG5=$(wpa_cli -i wlan0 scan_results 2>/dev/null | awk '$5=="<WIFI_SSID_5G>"{print $3}' | sort -n | tail -1)
      fi
      if [ -n "$SIG5" ] && [ "$SIG5" -ge -75 ]; then
        try_5g "$SIG5"
        continue
      else
        log "on 2.4G but 5G weak/absent (sig=${SIG5:-none}), stay"
        LAST_SWITCH=$NOW
      fi
    fi
  else
    ON24_SINCE=0
  fi

  # 断网处理
  if [ -z "$IP" ]; then
    [ "$DOWN_SINCE" = "0" ] && DOWN_SINCE=$NOW
    DUR=$((NOW - DOWN_SINCE))
    # 保命兜底：180 秒仍无 IP，放开所有网络（含被压住的 2.4G）后重连
    if [ "$DUR" -ge 180 ] && [ $((NOW - LAST_FALLBACK)) -ge 600 ]; then
      log "WARN offline ${DUR}s, release all networks and reconnect"
      wpa_cli -i wlan0 set_network 1 disabled 0 >> "$LOG" 2>&1
      wpa_cli -i wlan0 enable_network all >> "$LOG" 2>&1
      wpa_cli -i wlan0 reconnect >> "$LOG" 2>&1
      LAST_FALLBACK=$NOW
      LAST_RECONNECT=$NOW
      DOWN_SINCE=$NOW
    # 普通重连：60 秒无 IP 触发，120 秒冷却
    elif [ "$DUR" -ge 60 ] && [ $((NOW - LAST_RECONNECT)) -ge 120 ]; then
      log "no ip ${DUR}s, reconnect"
      wpa_cli -i wlan0 reconnect >> "$LOG" 2>&1
      LAST_RECONNECT=$NOW
    fi
  else
    DOWN_SINCE=0
  fi

  # 每 5 分钟记录链路质量
  if [ $((NOW - LAST_STAT)) -ge 300 ]; then
    RX=$(echo "$LINK" | sed -n 's/.*rx bitrate: //p')
    TX=$(echo "$LINK" | sed -n 's/.*tx bitrate: //p')
    log "stat ssid=${SSID:-none} freq=${FREQ:-0} sig=${SIG:-0} rx=$RX tx=$TX"
    LAST_STAT=$NOW
  fi

  pgrep -f "monwa[t]ch\.sh" >/dev/null 2>&1 || setsid sh /userdisk/diag/monwatch.sh < /dev/null > /dev/null 2>&1 &
  sleep 10
done
