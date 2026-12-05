#!/bin/sh
# 降速压测: 连续 拍照 -> 录像，记录每轮 fps 与 perf.log
LOG=/userdisk/cam/stress.log
: > "$LOG"
echo "stress start $(date '+%F %T')" >> "$LOG"
i=1
while [ "$i" -le 5 ]; do
    sh /userdisk/cam/camera.sh --shot --keepdisplay 300 > /tmp/stress_shot_$i.log 2>&1
    echo "--- shot $i rc=$? $(date '+%H:%M:%S') ---" >> "$LOG"
    grep -E "PHOTO|DNG|RAW saved" /userdisk/cam/last_run.log >> "$LOG" 2>/dev/null
    sh /userdisk/cam/camera.sh --rec 3 --keepdisplay 300 > /tmp/stress_rec_$i.log 2>&1
    echo "--- rec $i rc=$? $(date '+%H:%M:%S') ---" >> "$LOG"
    grep -E "REC start|REC stop|preview fps|SLOW|perf WARN" /userdisk/cam/last_run.log >> "$LOG" 2>/dev/null
    i=$((i + 1))
done
echo "stress done $(date '+%F %T')" >> "$LOG"
