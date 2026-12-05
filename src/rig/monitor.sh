#!/bin/sh
# 长周期诊断采集：30 秒采样，面向一周无人值守；分层保留，自动轮转
D=/userdisk/diag
MON=$D/mon.csv
EV=$D/events.log
APE=$D/app_samples.log
APS=$D/app_stats.csv
STATE=$D/app.state
LK=$D/inc.lock
APP=/userdata/applog/YD_PEN_APP.log
mkdir -p $D
[ -f "$MON" ] || echo "ts,up,ssid,freq,sig,sigavg,txrate,rxrate,retries,failed,txpkt,rxpkt,gw_avg,gw_loss,dns,ttfb,total,code,cap,status,cur_ma,cpu_mhz,gov,load,memavail" >> "$MON"
[ -f "$APS" ] || echo "ts,new,timeout,fail,error,ws" >> "$APS"

UP0=$(cut -d. -f1 /proc/uptime)
if [ "$UP0" -lt 300 ]; then
  echo "[$(date '+%F %T')] boot up=${UP0}s" >> $EV
  ls /sys/fs/pstore/ 2>/dev/null | sed 's/^/  pstore: /' >> $EV
else
  echo "[$(date '+%F %T')] monitor_start up=${UP0}s" >> $EV
fi

LAST_SSID="__init__"
n=0
while true; do
  TS=$(date '+%F %T')
  UP=$(cut -d. -f1 /proc/uptime)
  LINK=$(iw dev wlan0 link 2>/dev/null)
  SSID=$(echo "$LINK" | sed -n 's/^[[:space:]]*SSID: //p')
  case "$SSID" in
    *,*|*\"*) SSIDC="\"$(printf '%s' "$SSID" | sed 's/"/""/g')\"" ;;
    *) SSIDC="$SSID" ;;
  esac
  FREQ=$(echo "$LINK" | sed -n 's/.*freq:[[:space:]]*\([0-9]*\).*/\1/p')
  SIG=$(echo "$LINK" | sed -n 's/^[[:space:]]*signal:[[:space:]]*\(-*[0-9]*\) dBm.*/\1/p')
  TXR=$(echo "$LINK" | sed -n 's/.*tx bitrate:[[:space:]]*//p')
  RXR=$(echo "$LINK" | sed -n 's/.*rx bitrate:[[:space:]]*//p')
  ST=$(iw dev wlan0 station dump 2>/dev/null)
  SIGA=$(echo "$ST" | sed -n 's/^[[:space:]]*signal avg:[[:space:]]*\(-*[0-9]*\).*/\1/p')
  RT=$(echo "$ST" | sed -n 's/^[[:space:]]*tx retries:[[:space:]]*//p')
  TF=$(echo "$ST" | sed -n 's/^[[:space:]]*tx failed:[[:space:]]*//p')
  TP=$(echo "$ST" | sed -n 's/^[[:space:]]*tx packets:[[:space:]]*//p')
  RP=$(echo "$ST" | sed -n 's/^[[:space:]]*rx packets:[[:space:]]*//p')

  if [ "$SSID" != "$LAST_SSID" ]; then
    echo "[$TS] ssid_change '$LAST_SSID' -> '$SSID' up=${UP}s" >> $EV
    LAST_SSID="$SSID"
  fi

  GW=$(ip route 2>/dev/null | sed -n 's/^default via \([0-9.]*\).*/\1/p' | head -1)
  GA=""; GL=""
  if [ -n "$GW" ]; then
    P=$(ping -c 3 -i 0.2 -W 1 "$GW" 2>/dev/null)
    GL=$(echo "$P" | sed -n 's/.*, \([0-9]*\)% packet loss.*/\1/p')
    GA=$(echo "$P" | sed -n 's#.*rtt min/avg/max/mdev = [0-9.]*/\([0-9.]*\)/.*#\1#p')
  fi

  DNS=""; TTFB=""; TOT=""; CODE=""
  if [ $((n % 5)) -eq 0 ]; then
    R=$(curl -s -o /dev/null -w "%{time_namelookup},%{time_starttransfer},%{time_total},%{http_code}" --max-time 8 https://rlogs.youdao.com/rlog.php 2>/dev/null)
    DNS=$(echo "$R" | cut -d, -f1)
    TTFB=$(echo "$R" | cut -d, -f2)
    TOT=$(echo "$R" | cut -d, -f3)
    CODE=$(echo "$R" | cut -d, -f4)
  fi

  CAP=$(cat /sys/class/power_supply/battery/capacity 2>/dev/null)
  BST=$(cat /sys/class/power_supply/battery/status 2>/dev/null)
  CUR=$(cat /sys/class/power_supply/battery/current_now 2>/dev/null)
  CF=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null)
  case "$CF" in
    ''|*[!0-9]*) CMHZ=NA ;;
    *) CMHZ=$((CF / 1000)) ;;
  esac
  GOV=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor 2>/dev/null)
  LOAD=$(cut -d' ' -f1 /proc/loadavg)
  MEM=$(sed -n 's/^MemAvailable: *\([0-9]*\).*/\1/p' /proc/meminfo)

  echo "$TS,$UP,$SSIDC,$FREQ,$SIG,$SIGA,$TXR,$RXR,$RT,$TF,$TP,$RP,$GA,$GL,$DNS,$TTFB,$TOT,$CODE,$CAP,$BST,$CUR,$CMHZ,$GOV,$LOAD,$MEM" >> $MON
  date +%s > $D/last_seen

  # 应用日志：只做增量统计 + 少量原文样本，避免一周写爆存储
  if [ -f "$APP" ]; then
    # 锁串行化增量统计, 避免多实例重复计数; 超过 10 分钟的残留锁自动清理
    GOT=0
    mkdir "$LK" 2>/dev/null && GOT=1
    if [ "$GOT" = "0" ]; then
      find "$LK" -maxdepth 0 -mmin +10 -exec rmdir {} \; 2>/dev/null
      mkdir "$LK" 2>/dev/null && GOT=1
    fi
    if [ "$GOT" = "1" ]; then
      LINES=$(wc -l < "$APP" 2>/dev/null || echo 0)
      case "$LINES" in ''|*[!0-9]*) LINES=0 ;; esac
      LAST=$(cat "$STATE" 2>/dev/null || echo 0)
      case "$LAST" in ''|*[!0-9]*) LAST=0 ;; esac
      [ "$LINES" -lt "$LAST" ] && LAST=0
      if [ "$LINES" -gt "$LAST" ]; then
        tail -n +$((LAST + 1)) "$APP" > /tmp/diag_new.txt 2>/dev/null
        NEWN=$(wc -l < /tmp/diag_new.txt)
        TO=$(grep -ciE "timeout|timed out" /tmp/diag_new.txt)
        FA=$(grep -ciE "fail" /tmp/diag_new.txt)
        ER=$(grep -ciE "exception|error" /tmp/diag_new.txt)
        WS=$(grep -ciE "websocket|bad connection|invalid state" /tmp/diag_new.txt)
        echo "$TS,$NEWN,$TO,$FA,$ER,$WS" >> $APS
        grep -iE "timeout|timed out|fail|exception|bad connection|invalid state|disconnect" /tmp/diag_new.txt | head -n 10 | sed "s/^/[$TS] /" >> $APE
        echo "$LINES" > "$STATE"
      fi
      rmdir "$LK" 2>/dev/null
    fi
  fi

  # 轮转：mon.csv 约保留 3 周，统计表约 7 天，原文样本只留近期
  if [ $((n % 100)) -eq 0 ] && [ $n -gt 0 ]; then
    SZ=$(wc -c < "$MON" 2>/dev/null || echo 0)
    [ "$SZ" -gt 12000000 ] && { HDR=$(head -n 1 "$MON"); { echo "$HDR"; tail -n 59999 "$MON"; } > "$MON.tmp" && mv "$MON.tmp" "$MON"; }
    SZ=$(wc -c < "$APS" 2>/dev/null || echo 0)
    [ "$SZ" -gt 2000000 ] && { HDR=$(head -n 1 "$APS"); { echo "$HDR"; tail -n 19999 "$APS"; } > "$APS.tmp" && mv "$APS.tmp" "$APS"; }
    SZ=$(wc -c < "$APE" 2>/dev/null || echo 0)
    [ "$SZ" -gt 2000000 ] && { tail -n 5000 "$APE" > "$APE.tmp" && mv "$APE.tmp" "$APE"; }
    SZ=$(wc -c < "$EV" 2>/dev/null || echo 0)
    [ "$SZ" -gt 1000000 ] && { tail -n 5000 "$EV" > "$EV.tmp" && mv "$EV.tmp" "$EV"; }
  fi

  n=$((n + 1))
  sleep 30
done
