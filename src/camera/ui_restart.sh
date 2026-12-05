#!/bin/sh
# 清理重复的 GUI 守护/进程, 只保留一套主界面
pkill -f /usr/bin/runDictPen
pkill -f /usr/bin/runCapFrame
sleep 0.5
i=0
while [ $i -lt 8 ]; do
    pkill -9 -f miniapp
    pkill -9 -f CaptureFrame
    sleep 0.3
    [ -z "$(pidof miniapp)" ] && break
    i=$((i + 1))
done
echo "killed: miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)] tries=$i"

setsid /usr/bin/guardian_run /usr/bin/runDictPen </dev/null >/dev/null 2>&1 &
setsid /usr/bin/guardian_run /usr/bin/runCapFrame </dev/null >/dev/null 2>&1 &
sleep 1.5
echo "started: miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)]"
