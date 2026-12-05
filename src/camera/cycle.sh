#!/bin/sh
# 隔离压测: cycle.sh shot|rec [N]
# 记录每步开始/结束、CmaFree，并每 2 秒落盘一次系统快照（重启前最后状态）
MODE=$1
N=${2:-6}
LOG=/userdisk/cam/cycle.log
SNAP=/userdisk/cam/snap.log
: > "$LOG"
: > "$SNAP"

(
    while :; do
        echo "--- $(date '+%H:%M:%S')" >> "$SNAP"
        grep -E "Cma|MemAvailable" /proc/meminfo >> "$SNAP"
        uptime >> "$SNAP"
        echo "dpms=$(cat /sys/class/drm/card0-DSI-1/dpms 2>/dev/null) gov=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor 2>/dev/null) freq=$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null) ied=$(pidof input-event-daemon) kd=$(pgrep -fc 'camera --keepdisplay')" >> "$SNAP"
        dmesg | tail -4 >> "$SNAP"
        sync
        sleep 2
    done
) &
SPID=$!

i=1
while [ "$i" -le "$N" ]; do
    echo "$MODE $i start $(date '+%H:%M:%S') $(grep CmaFree /proc/meminfo)" >> "$LOG"
    if [ "$MODE" = "shot" ]; then
        KEEP=${KEEP:-0}
        sh /userdisk/cam/camera.sh --shot --keepdisplay "$KEEP" > /tmp/cycle_$i.log 2>&1
    else
        sh /userdisk/cam/camera.sh --rec 3 --keepdisplay 300 > /tmp/cycle_$i.log 2>&1
    fi
    RC=$?
    echo "$MODE $i done rc=$RC $(date '+%H:%M:%S') $(grep CmaFree /proc/meminfo)" >> "$LOG"
    grep -E "PHOTO raw=|REC stop|preview fps" /userdisk/cam/last_run.log >> "$LOG" 2>/dev/null
    i=$((i + 1))
done

kill "$SPID" 2>/dev/null
echo "$MODE test done $(date '+%H:%M:%S')" >> "$LOG"
