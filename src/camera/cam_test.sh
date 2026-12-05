#!/bin/sh
pkill -f "guardian_run /usr/bin/runDictPen" 2>/dev/null
pkill -f "guardian_run /usr/bin/runCapFrame" 2>/dev/null
pkill -9 -f miniapp 2>/dev/null
pkill -9 -f CaptureFrame 2>/dev/null
sleep 0.6
setsid /usr/bin/rkaiq_3A_server >/dev/null 2>&1 &
sleep 1.2
echo "== 960x720 x30 =="
t0=$(date +%s%N)
v4l2-ctl -d /dev/video29 --set-fmt-video=width=960,height=720,pixelformat=NV12 --stream-mmap --stream-count=30 --stream-to=/tmp/t960.raw 2>&1 | tail -2
t1=$(date +%s%N)
echo "elapsed_ms=$(( (t1-t0)/1000000 ))"
ls -l /tmp/t960.raw
echo "== 640x480 x30 =="
t0=$(date +%s%N)
v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12 --stream-mmap --stream-count=30 --stream-to=/tmp/t640.raw 2>&1 | tail -2
t1=$(date +%s%N)
echo "elapsed_ms=$(( (t1-t0)/1000000 ))"
ls -l /tmp/t640.raw
echo "== switch to 2592x1944 x2 =="
v4l2-ctl -d /dev/video29 --set-fmt-video=width=2592,height=1944,pixelformat=NV12 --stream-mmap --stream-count=2 --stream-to=/tmp/t5m.raw 2>&1 | tail -2
ls -l /tmp/t5m.raw
killall rkaiq_3A_server 2>/dev/null
echo "== restart ui =="
setsid /usr/bin/guardian_run /usr/bin/runDictPen >/dev/null 2>&1 &
setsid /usr/bin/guardian_run /usr/bin/runCapFrame >/dev/null 2>&1 &
sleep 1
pidof miniapp
echo done
