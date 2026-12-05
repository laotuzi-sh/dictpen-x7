#!/bin/sh
echo "== freetype =="
ls /usr/lib/libfreetype* /lib/libfreetype* 2>/dev/null
echo "== v4l2m2m hw decode =="
V=$(ls /userdisk/videos/VID_*.mp4 | head -1)
t0=$(date +%s%N)
ffmpeg -v error -y -c:v h264_v4l2m2m -i "$V" -vf scale=960:480 -pix_fmt rgb24 -f rawvideo /tmp/pv2.raw 2>/tmp/pv2.err
rc=$?
t1=$(date +%s%N)
echo "rc=$rc hw_ms=$(( (t1-t0)/1000000 )) size=$(stat -c %s /tmp/pv2.raw 2>/dev/null)"
head -3 /tmp/pv2.err
echo "== v4l2 dec node =="
ls /dev/video* 2>/dev/null
