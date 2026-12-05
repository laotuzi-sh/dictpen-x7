#!/bin/sh
# 快速验证：停 UI 后用已知可用的管线播放 30 秒片段，7 秒时检查显示平面
pkill -f "guardian_run /usr/bin/runDictPen"
pkill -f "/usr/bin/runDictPen"
pkill -9 -f "/usr/bin/miniapp"
pkill -9 -f "/usr/bin/CaptureFrame"
pkill -9 -f vidrec
sleep 1
echo "---clients---"
cat /sys/kernel/debug/dri/0/clients
echo 200 > /sys/class/backlight/backlight/brightness
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_VIDEO_FLIP_USE_RGA=1
ffmpeg -hide_banner -loglevel error -re -i /userdisk/videos/test30.mp4 -an -vf transpose=2,scale=480:-2 -f image2pipe -vcodec mjpeg -q:v 6 - 2>/tmp/q_ff.err | gst-launch-1.0 -q fdsrc ! jpegparse ! jpegdec ! videoconvert ! videoflip method=counterclockwise ! kmssink sync=false &
sleep 7
echo "---plane---"
sed -n '1,8p' /sys/kernel/debug/dri/0/state
pkill -9 -f gst-launch-1.0
pkill -9 -f ffmpeg
sleep 1
sh /userdisk/cam/ui_restart.sh
