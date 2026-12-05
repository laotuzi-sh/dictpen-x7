#!/bin/sh
echo "== input-event-daemon =="
ls -l /etc/input-event-daemon.conf /etc/input-event* 2>/dev/null
cat /etc/input-event-daemon.conf 2>/dev/null
echo "== adc keys =="
cat /proc/bus/input/devices | sed -n '/adc-keys/,/^$/p'
echo "== oem dir =="
ls /oem/YoudaoDictPen/output | head -30
echo "== miniapp config =="
ls -la /userdisk/miniapp/config /userdisk/miniapp/downloaded 2>/dev/null | head -30
echo "== init scripts =="
ls /etc/init.d/ | head -50
echo "== backlight =="
ls /sys/class/backlight/ 2>/dev/null
for f in /sys/class/backlight/*/brightness; do echo "$f = $(cat $f 2>/dev/null)"; done
echo "== boot hook search =="
grep -l "runDictPen" /etc/init.d/* /etc/*.sh /usr/bin/*.sh 2>/dev/null | head
echo "== free =="
free -m
