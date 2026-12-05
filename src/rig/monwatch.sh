#!/bin/sh
# 一级守护：每 60 秒确保采集器与网络监听都在运行（与 netwatch 互为备份）
D=/userdisk/diag
LOG=$D/events.log
mkdir -p $D
while true; do
  if ! pgrep -f "moni[t]or\.sh" >/dev/null 2>&1; then
    echo "[$(date '+%F %T')] restart monitor" >> $LOG
    setsid sh $D/monitor.sh < /dev/null > /dev/null 2>&1 &
  fi
  if ! pgrep -f "netwatc[h]\.sh" >/dev/null 2>&1; then
    echo "[$(date '+%F %T')] restart netwatch" >> $LOG
    setsid sh /userdisk/net/netwatch.sh < /dev/null > /dev/null 2>&1 &
  fi
  sleep 60
done
