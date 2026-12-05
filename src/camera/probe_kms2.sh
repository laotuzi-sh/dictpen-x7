#!/bin/sh
# 修复注册表缓存后测试 kmssink 是否真正进入 PLAYING 并占用显示平面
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
sleep 1
cat /sys/kernel/debug/dri/0/clients
echo "=== drm state before ==="
head -30 /sys/kernel/debug/dri/0/state 2>/dev/null
echo "=== start gst ==="
export GST_VIDEO_FLIP_USE_RGA=1
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
rm -f /tmp/gst2.log
gst-launch-1.0 -v videotestsrc num-buffers=600 ! video/x-raw,format=NV12,width=480,height=960,framerate=30/1 ! kmssink sync=false > /tmp/gst2.log 2>&1 &
GPID=$!
n=0
while [ $n -lt 30 ]; do
    sleep 1
    n=$((n+1))
    if grep -q "Setting pipeline to PLAYING" /tmp/gst2.log 2>/dev/null; then
        echo "PLAYING reached after ${n}s"
        break
    fi
    if ! kill -0 $GPID 2>/dev/null; then
        echo "gst exited after ${n}s"
        break
    fi
done
echo "=== gst log ==="
tail -30 /tmp/gst2.log
echo "=== fds ==="
PID=$(pidof gst-launch-1.0)
echo "pid=$PID"
[ -n "$PID" ] && ls -l /proc/$PID/fd 2>/dev/null | grep -E "dri|mpp"
echo "=== drm state during ==="
head -40 /sys/kernel/debug/dri/0/state 2>/dev/null
echo "=== backlight ==="
echo 200 > /sys/class/backlight/backlight/brightness
sleep 3
kill -9 $GPID 2>/dev/null
sleep 1
echo "=== restore UI ==="
sh /userdisk/cam/ui_restart.sh
