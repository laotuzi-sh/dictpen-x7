#!/bin/sh
stopui() {
    pkill -f "guardian_run /usr/bin/runDictPen"
    pkill -f "/usr/bin/runDictPen"
    pkill -9 -f "/usr/bin/miniapp"
    pkill -9 -f "/usr/bin/CaptureFrame"
    sleep 1
}
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_VIDEO_FLIP_USE_RGA=1
stopui
echo "===A: videoconvert ! kmssink==="
gst-launch-1.0 -v filesrc location=/tmp/test15.mjpeg ! jpegparse ! jpegdec ! videoconvert ! kmssink sync=false > /tmp/a.log 2>&1 &
P=$!
sleep 6
sed -n '1,8p' /sys/kernel/debug/dri/0/state
kill -9 $P 2>/dev/null
sleep 1
tail -6 /tmp/a.log
echo "===B: videoconvert ! videoflip ! kmssink==="
gst-launch-1.0 -v filesrc location=/tmp/test15.mjpeg ! jpegparse ! jpegdec ! videoconvert ! videoflip method=counterclockwise ! kmssink sync=false > /tmp/b.log 2>&1 &
P=$!
sleep 6
sed -n '1,8p' /sys/kernel/debug/dri/0/state
kill -9 $P 2>/dev/null
sleep 1
tail -6 /tmp/b.log
sh /userdisk/cam/ui_restart.sh
