#!/bin/sh
echo "== ffmpeg encoders =="
ffmpeg -hide_banner -encoders 2>/dev/null | grep -iE "264|hevc|mpp|h265|vp8" | head
echo "== gst enc =="
gst-inspect-1.0 2>/dev/null | grep -iE "mpp|h264|h265|enc" | head -30
echo "== gst plugins dir =="
ls /usr/lib/gstreamer-1.0 2>/dev/null | head -40
echo "== vendor bins =="
ls /usr/bin | grep -iE "cam|photo|video|record|media|enc|cap" | head -40
echo "== libs =="
ls /usr/lib | grep -iE "cam|venc|encoder|mpp|rga|media" | head -40
echo "== test bin exit codes =="
for a in "" "-v" "-?" "--help" "-w 1920 -h 1080 -i /tmp/in1080.yuv -o /tmp/t1.h264 -n 3"; do
  timeout 8 /bin/mpi_enc_test $a >/tmp/lg 2>&1
  echo "args[$a] rc=$? log=$(wc -c </tmp/lg)"
done
ls -l /tmp/t1.h264 2>/dev/null
