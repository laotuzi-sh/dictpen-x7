#!/bin/sh
echo "== backlight =="
cat /sys/class/backlight/backlight/brightness 2>/dev/null
cat /sys/class/backlight/backlight/max_brightness 2>/dev/null
echo "== procs =="
ps | awk '/camera|miniapp|guardian|rkaiq/ && !/awk/ {print}'
echo "== screen state =="
ls -l /tmp/.screen_state 2>/dev/null
echo "== drm summary =="
head -40 /sys/kernel/debug/dri/0/summary 2>/dev/null
echo "== applog =="
ALOG=/userdata/applog/YD_PEN_APP.log
if [ ! -f "$ALOG" ]; then
  ALOG=$(ls -t /userdata/applog/DictPen_*.log 2>/dev/null | head -1)
fi
if [ -n "$ALOG" ] && [ -f "$ALOG" ]; then
  echo "$ALOG"
  tail -15 "$ALOG" 2>/dev/null
else
  echo "no app log found under /userdata/applog"
fi
echo "== camwatch log =="
tail -6 /userdisk/cam/camwatch.log
