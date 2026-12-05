#!/bin/sh
echo "== fonts =="
ls /usr/share/fonts 2>/dev/null
find /usr/share /oem /userdisk /data -maxdepth 6 \( -name "*.ttf" -o -name "*.ttc" -o -name "*.otf" \) 2>/dev/null | head -10
echo "== ffmpeg decoders =="
ffmpeg -hide_banner -decoders 2>/dev/null | grep -E "h264|mjpeg" | head -6
echo "== jpeg decode bench =="
J=$(ls /userdisk/photos/IMG_*.jpg | head -1)
echo "$J"
t0=$(date +%s%N)
ffmpeg -v error -y -i "$J" -vf scale=960:480:force_original_aspect_ratio=decrease -pix_fmt rgb24 -f rawvideo /tmp/pj.raw
t1=$(date +%s%N)
echo "jpeg_ms=$(( (t1-t0)/1000000 )) size=$(stat -c %s /tmp/pj.raw)"
echo "== video decode bench =="
V=$(ls /userdisk/videos/VID_*.mp4 | head -1)
echo "$V"
t0=$(date +%s%N)
ffmpeg -v error -y -i "$V" -vf scale=960:480 -pix_fmt rgb24 -f rawvideo /tmp/pv.raw
t1=$(date +%s%N)
echo "video_ms=$(( (t1-t0)/1000000 )) size=$(stat -c %s /tmp/pv.raw)"
ffprobe -v error -show_entries format=duration -of default=nw=1 "$V" 2>/dev/null
