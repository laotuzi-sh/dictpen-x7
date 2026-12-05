#!/bin/sh
# 监听网络变化：SSID 或 IP 变化时自动重新应用优化；同时兼作 monwatch 的备份守护
LOG=/userdisk/net/netwatch.log
LAST=""
WAS_UP=0
mkdir -p /userdisk/net
while true; do
  SSID=$(iw dev wlan0 link 2>/dev/null | sed -n 's/.*SSID: //p')
  IP=$(ip -4 -o addr show wlan0 2>/dev/null | awk '{print $4}' | head -1)
  CUR="$SSID|$IP"
  if [ -n "$IP" ]; then
    if [ "$CUR" != "$LAST" ] || [ "$WAS_UP" = "0" ]; then
      echo "[$(date '+%F %T')] link up -> $CUR" >> "$LOG"
      sh /userdisk/net/netopt.sh
      LAST="$CUR"
    fi
    WAS_UP=1
  else
    WAS_UP=0
  fi
  # 采集器守护
  pgrep -f "monwa[t]ch\.sh" >/dev/null 2>&1 || setsid sh /userdisk/diag/monwatch.sh < /dev/null > /dev/null 2>&1 &
  sleep 8
done
