#!/bin/sh
# 调试 kmssink：停 UI 后打印 DRM 状态并以 debug 日志运行
echo "=== drm status ==="
for f in /sys/class/drm/card*/status; do echo "$f: $(cat $f)"; done
echo "--- modes ---"
cat /sys/class/drm/card0-DSI-1/modes 2>/dev/null
echo "--- enabled ---"
cat /sys/class/drm/card0-DSI-1/enabled 2>/dev/null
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
echo "killed: miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)]"
sleep 1
echo "=== dri clients ==="
cat /sys/kernel/debug/dri/0/clients
echo "=== backlight ==="
echo 200 > /sys/class/backlight/backlight/brightness
echo "=== kmssink inspect ==="
gst-inspect-1.0 kmssink 2>&1 | grep -A2 -iE "connector-id|plane-id|force-modesetting|bus-id|driver-name"
echo "=== play debug ==="
export GST_VIDEO_FLIP_USE_RGA=1
GST_DEBUG_NO_COLOR=1 GST_DEBUG=kmssink:7,kmsallocator:6 timeout 6 gst-launch-1.0 -v videotestsrc num-buffers=1 ! video/x-raw,width=480,height=960,framerate=30/1 ! kmssink force-modesetting=true 2>&1 | tail -60
echo "=== restore UI ==="
sh /userdisk/cam/ui_restart.sh
