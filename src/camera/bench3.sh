#!/bin/sh
echo "== whoami =="
id
echo "== freetype headers =="
ls /usr/include/freetype2 2>/dev/null | head -5
ls /usr/include/freetype2/freetype 2>/dev/null | head -5
echo "== native 640x480 decode =="
V=$(ls /userdisk/videos/VID_*.mp4 | head -1)
t0=$(date +%s%N)
ffmpeg -v error -y -i "$V" -pix_fmt rgb24 -f rawvideo /tmp/pv3.raw
t1=$(date +%s%N)
sz=$(stat -c %s /tmp/pv3.raw)
echo "ms=$(( (t1-t0)/1000000 )) size=$sz frames=$((sz/(640*480*3)))"
echo "== gst =="
which gst-launch-1.0 2>/dev/null
gst-inspect-1.0 2>/dev/null | grep -E "mppvideodec|kmssink|waylandsink" | head -5
