#!/bin/sh
# 相机 App 方向配置恢复为 imgrot=0（sensor 0x0101=0x03 厂商方向），并抓屏确认
LOG=/userdisk/diag/panelshot_conf.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== conf+panelshot start $(date)"
echo "270 0" > /userdisk/cam/ui.conf
echo "ui.conf now: $(cat /userdisk/cam/ui.conf)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "cf_guards=$CF_GUARDS cf_pid=$(pidof CaptureFrame)"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1
cd /userdisk/cam
./camera --panelshot /userdisk/cam/panel_conf.png
echo "rc=$?"
ls -l /userdisk/cam/panel_conf.png
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
echo "=== done $(date)"
