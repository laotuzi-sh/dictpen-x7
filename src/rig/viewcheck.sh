#!/bin/sh
echo "=== ALL INPUT ==="
grep -E "^N:|^H:" /proc/bus/input/devices 2>/dev/null
echo "=== DRM OWNER ==="
for p in /proc/[0-9]*/fd/*; do
  t=$(readlink "$p" 2>/dev/null)
  case "$t" in
    */dri/card0) echo "owner_pid=$(echo $p | cut -d/ -f3) fd=$p";;
  esac
done 2>/dev/null | head -8
echo "=== PHOTOS ==="
ls -l /userdisk/photos/ 2>/dev/null | tail -8
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,codec_name,pix_fmt -of default=nw=1 /userdisk/photos/IMG_20261120_213317.jpg 2>&1 | head -8
echo "=== UI PROCS ==="
ps | grep -iE "miniapp|ui|gui|lvgl" | grep -v grep | head -8
echo "=== DONE ==="
