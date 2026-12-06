#!/bin/sh
# rawstress.sh - 无屏幕诊断: 暂停主界面守护, 交替跑 ISP 预览与 RAW 抓帧
DIR=/userdisk/cam
LOG=$DIR/rawstress.log
LOCK=$DIR/rawstress.lock

if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK" 2>/dev/null)" 2>/dev/null; then
    echo "rawstress already running"
    exit 3
fi
echo $$ > "$LOCK"

DP_PIDS=""
CF_PIDS=""
resume_guardians() {
    for p in $DP_PIDS; do kill -CONT "$p" 2>/dev/null; done
    for p in $CF_PIDS; do kill -CONT "$p" 2>/dev/null; done
    DP_PIDS=""
    CF_PIDS=""
}
cleanup() {
    resume_guardians
    rm -f "$LOCK"
}
trap 'cleanup' EXIT INT TERM

DP_PIDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runDictPen")
CF_PIDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
for p in $DP_PIDS; do kill -STOP "$p" 2>/dev/null; done
for p in $CF_PIDS; do kill -STOP "$p" 2>/dev/null; done
sleep 0.3

i=0
while [ $i -lt 6 ]; do
    for p in $(pidof miniapp); do kill -9 "$p" 2>/dev/null; done
    for p in $(pidof CaptureFrame); do kill -9 "$p" 2>/dev/null; done
    sleep 0.3
    if [ -z "$(pidof miniapp)" ] && [ -z "$(pidof CaptureFrame)" ]; then break; fi
    i=$((i + 1))
done

"$DIR/rawstress" "$@" > "$LOG" 2>&1
RC=$?
echo "rawstress rc=$RC (log: $LOG)"
exit $RC
