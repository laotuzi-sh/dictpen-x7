#!/bin/sh
for f in /usr/bin/merge_video.sh /usr/bin/video_play_by_gst.sh /usr/bin/camera_rule.sh /usr/bin/cap_raw_img.sh /usr/bin/runCapTools /usr/bin/runCapFrame; do
  echo "===== $f ====="
  head -40 "$f" 2>/dev/null
done
echo "===== rockaa_capt strings ====="
strings /usr/bin/rockaa_capt 2>/dev/null | grep -iE "usage|record|video|h264|mp4|mpp|venc|fps|width|height" | head -40
echo "===== hal-camera strings ====="
strings /usr/bin/hal-camera 2>/dev/null | grep -iE "usage|record|video|h264|mp4|mpp|venc" | head -30
echo "===== CaptureFrame strings ====="
strings /usr/bin/CaptureFrame 2>/dev/null | grep -iE "record|video|h264|mp4|venc|mpp" | head -30
echo "===== python? ====="
ls /usr/bin/python* /usr/bin/gcc* /usr/bin/cc 2>/dev/null
