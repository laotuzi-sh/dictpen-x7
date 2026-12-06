#!/bin/sh
# 抓取真实面板显示，比较 imgrot=180 与 0 的屏上方向
LOG=/userdisk/diag/panelshot2.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== panelshot2 start $(date)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "cf_guards=$CF_GUARDS cf_pid=$(pidof CaptureFrame)"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1
cd /userdisk/cam
./camera --panelshot /userdisk/cam/panel_180.png --imgrot 180
echo "rc180=$?"
./camera --panelshot /userdisk/cam/panel_0.png --imgrot 0
echo "rc0=$?"
ls -l /userdisk/cam/panel_180.png /userdisk/cam/panel_0.png
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
echo "=== panelshot2 done $(date)"
