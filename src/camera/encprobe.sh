#!/bin/sh
echo "=== v4l2 devices ==="
v4l2-ctl --list-devices 2>/dev/null
echo "=== gst plugins ==="
gst-inspect-1.0 2>/dev/null | grep -i -E 'mpp|h264|jpeg|v4l2|rockchip' | head -50
echo "=== ffmpeg encoders ==="
ffmpeg -hide_banner -encoders 2>/dev/null | grep -i -E 'h264|mjpeg'
echo "=== mpp libs ==="
ls -l /usr/lib/libmpp* /usr/lib/*/libmpp* /oem/lib/libmpp* 2>/dev/null
echo "=== video29 formats ==="
v4l2-ctl -d /dev/video29 --list-formats-ext 2>/dev/null | head -40
