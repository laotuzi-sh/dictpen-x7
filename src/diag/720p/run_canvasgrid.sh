#!/bin/sh
# 用相机 App 的 canvasgrid 在真实 ISP 通路上验证 180° 配置；并导出 sensor 模式日志
LOG=/userdisk/diag/canvasgrid.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== canvasgrid start $(date)"
dmesg | grep -E "gc05a2_s_stream" > /userdisk/diag/s_stream.log
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "cf_guards=$CF_GUARDS cf_pid=$(pidof CaptureFrame)"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1
cd /userdisk/cam
./camera --canvasgrid
echo "camera rc=$?"
ls -l /userdisk/cam/canvas_0.png /userdisk/cam/canvas_180.png
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
ps w | grep -E "CaptureFrame|rkaiq" | grep -v grep
echo "=== canvasgrid done $(date)"
