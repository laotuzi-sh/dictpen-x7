#!/bin/sh
# 用文件源测试 gst 播放链，排除 ffmpeg 管道因素
[ -f /tmp/test15.mjpeg ] || ffmpeg -hide_banner -loglevel error -ss 0 -t 15 -i /userdisk/videos/BV1DKkkz4EHN_16.mp4 -an -vf transpose=2,scale=480:-2 -f mjpeg -q:v 6 /tmp/test15.mjpeg
ls -l /tmp/test15.mjpeg
pkill -f "guardian_run /usr/bin/runDictPen"
pkill -f "/usr/bin/runDictPen"
pkill -9 -f "/usr/bin/miniapp"
pkill -9 -f "/usr/bin/CaptureFrame"
sleep 1
echo "---clients---"
cat /sys/kernel/debug/dri/0/clients
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
GST_DEBUG=2 gst-launch-1.0 -v filesrc location=/tmp/test15.mjpeg ! jpegparse ! jpegdec ! videoconvert ! video/x-raw,format=NV12 ! kmssink force-aspect-ratio=true sync=false > /tmp/gst_test.log 2>&1 &
GPID=$!
sleep 6
echo "---plane---"
sed -n '1,10p' /sys/kernel/debug/dri/0/state
sleep 10
kill $GPID 2>/dev/null
echo "---gstlog---"
tail -30 /tmp/gst_test.log
sh /userdisk/cam/ui_restart.sh
