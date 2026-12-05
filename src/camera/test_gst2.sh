#!/bin/sh
# 文件源 + 完整管线，15 秒时采样，30 秒后输出日志
pkill -f "guardian_run /usr/bin/runDictPen"
pkill -f "/usr/bin/runDictPen"
pkill -9 -f "/usr/bin/miniapp"
pkill -9 -f "/usr/bin/CaptureFrame"
pkill -9 -f vidrec
sleep 1
echo 200 > /sys/class/backlight/backlight/brightness
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_VIDEO_FLIP_USE_RGA=1
GST_DEBUG=2 gst-launch-1.0 -v filesrc location=/tmp/test15.mjpeg ! jpegparse ! jpegdec ! videoconvert ! videoflip method=counterclockwise ! kmssink sync=false > /tmp/g.log 2>&1 &
GP=$!
sleep 15
echo "---plane at 15s---"
sed -n '1,8p' /sys/kernel/debug/dri/0/state
sleep 14
kill -9 $GP 2>/dev/null
echo "---gst log---"
tail -40 /tmp/g.log
sh /userdisk/cam/ui_restart.sh
