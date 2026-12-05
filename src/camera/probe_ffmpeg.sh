#!/bin/sh
# 测试 ffmpeg 软解 -> rawvideoparse -> videoflip -> kmssink
echo "=== rawvideoparse ==="
gst-inspect-1.0 rawvideoparse 2>&1 | head -5
echo "=== registry ==="
ls -l /userdisk/cam/gst-registry.bin 2>/dev/null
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
echo "=== play ==="
export GST_VIDEO_FLIP_USE_RGA=1
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
rm -f /tmp/ff.log /tmp/gst3.log
( ffmpeg -hide_banner -loglevel warning -re -i /userdisk/videos/VID_20261122_212133.mp4 -an -f rawvideo -pix_fmt nv12 - 2>/tmp/ff.log | \
  gst-launch-1.0 -v fdsrc ! rawvideoparse format=nv12 width=640 height=480 framerate=20/1 ! videoflip method=counterclockwise ! kmssink sync=false > /tmp/gst3.log 2>&1 ) &
n=0
while [ $n -lt 20 ]; do
    sleep 1
    n=$((n+1))
    grep -q "Setting pipeline to PLAYING" /tmp/gst3.log 2>/dev/null && break
done
echo "elapsed=${n}s"
echo "=== gst log ==="
tail -25 /tmp/gst3.log
echo "=== ffmpeg log ==="
tail -10 /tmp/ff.log
echo "=== drm state ==="
sed -n '1,20p' /sys/kernel/debug/dri/0/state 2>/dev/null
echo "=== backlight ==="
echo 200 > /sys/class/backlight/backlight/brightness
sleep 3
pkill -9 -f gst-launch-1.0
pkill -9 -f "ffmpeg -hide_banner"
sleep 1
echo "=== restore UI ==="
sh /userdisk/cam/ui_restart.sh
