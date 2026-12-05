#!/bin/sh
# watch.sh <video-file> [ccw|cw|none]
# 软件解码播放视频（不经过 MPP 硬解），播放期间接管屏幕，结束后恢复桌面 UI。
FILE="$1"
ROT="${2:-ccw}"
[ -f "$FILE" ] || { echo "no file: $FILE"; exit 1; }
case "$ROT" in
  cw)   VF="transpose=1,scale=480:-2" ;;
  none) VF="scale=480:-2" ;;
  *)    VF="transpose=2,scale=480:-2" ;;
esac
LOG=/userdisk/cam/watch.log
exec >>"$LOG" 2>&1
echo "===== $(date) watch $FILE rot=$ROT ====="
export GST_REGISTRY=/userdisk/cam/gst-registry.bin
export HOME=/tmp
export XDG_CACHE_HOME=/tmp
export GST_VIDEO_FLIP_USE_RGA=1

# 1. 停 UI，释放 DRM master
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
sleep 0.5
j=0
while [ $j -lt 10 ]; do
    grep -q miniapp /sys/kernel/debug/dri/0/clients 2>/dev/null || break
    sleep 0.3
    j=$((j+1))
done
echo "ui stopped: miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)]"
cat /sys/kernel/debug/dri/0/clients
echo 200 > /sys/class/backlight/backlight/brightness

# 2. 触摸退出：先清空残留事件并给 3 秒保护期，之后触摸一次即结束播放
DPID=""
for n in /sys/class/input/event*/device/name; do
    case "$(cat $n 2>/dev/null)" in
        *hyn*|*Hyn*) TOUCH="/dev/input/$(basename $(dirname $(dirname $n)))"; break ;;
    esac
done
echo "touch=$TOUCH"
if [ -n "$TOUCH" ]; then
    timeout 1 dd if="$TOUCH" bs=24 count=1000 of=/dev/null 2>/dev/null
    ( sleep 3; if dd if="$TOUCH" bs=24 count=1 of=/dev/null 2>/dev/null; then pkill -f "gst-launch-1.0 -q fdsrc"; fi ) &
    DPID=$!
fi

# 3. 播放：ffmpeg 软解转 MJPEG -> GStreamer 解码显示，同时输出音频
ffmpeg -hide_banner -loglevel error -re -i "$FILE" \
    -map 0:v:0 -an -vf "$VF" -f image2pipe -vcodec mjpeg -q:v 6 - \
    -map 0:a:0 -vn -f alsa plughw:0,0 2>/tmp/watch_ff.err | \
gst-launch-1.0 -q fdsrc ! jpegparse ! jpegdec ! videoconvert ! videoflip method=counterclockwise ! kmssink sync=false
echo "playback ended rc=$?"
[ -n "$DPID" ] && kill $DPID 2>/dev/null

# 4. 恢复桌面
sh /userdisk/cam/ui_restart.sh
echo "===== $(date) done ====="
