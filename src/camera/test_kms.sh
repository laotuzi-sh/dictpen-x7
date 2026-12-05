#!/bin/sh
# 测试 kmssink 是否能在停掉 UI 后正常显示；结束后恢复 UI
echo "=== stop UI ==="
pkill -f "guardian_run /usr/bin/runDictPen"
pkill -f "/usr/bin/runDictPen"
i=0
while [ $i -lt 10 ]; do
    pkill -9 -f "/usr/bin/miniapp"
    pkill -9 -f "/usr/bin/CaptureFrame"
    sleep 0.3
    [ -z "$(pidof miniapp)" ] && break
    i=$((i+1))
done
echo "killed: miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)] tries=$i"
sleep 1
echo "=== dri clients ==="
cat /sys/kernel/debug/dri/0/clients
echo "=== backlight ==="
echo 200 > /sys/class/backlight/backlight/brightness
cat /sys/class/backlight/backlight/brightness
echo "=== play test ==="
export GST_VIDEO_FLIP_USE_RGA=1
timeout 8 gst-launch-1.0 videotestsrc num-buffers=200 ! video/x-raw,width=480,height=960,framerate=30/1 ! kmssink 2>&1 | tail -15
echo "=== restore UI ==="
sh /userdisk/cam/ui_restart.sh
