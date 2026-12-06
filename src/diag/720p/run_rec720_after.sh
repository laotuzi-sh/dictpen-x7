#!/bin/sh
# 方向修复后 720p60 硬编码录像回归：vidrec 录 4s -> h264 -> 抽帧/YAVG 检查
LOG=/userdisk/diag/rec720_after.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== rec720_after start $(date)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "cf_guards=$CF_GUARDS"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
FMT=SGRBG10_1X10/1280x720
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=1280,height=720,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 6
echo "crc_before=$(dmesg | grep -c csi2-hw)"
/userdisk/vidrec/vidrec /dev/video29 1280 720 60 4 /userdisk/vidrec/rec720_after.h264 --copy
echo "vidrec rc=$?"
echo "crc_after=$(dmesg | grep -c csi2-hw)"
ls -l /userdisk/vidrec/rec720_after.h264
echo "--- YAVG sample"
ffmpeg -v error -i /userdisk/vidrec/rec720_after.h264 -vf signalstats,metadata=print:key=lavfi.signalstats.YAVG -frames:v 30 -f null - 2>&1 | tail -n 6
ffmpeg -v error -ss 1 -i /userdisk/vidrec/rec720_after.h264 -frames:v 1 -y /userdisk/vidrec/rec720_after_f1.jpg
echo "--- restore 2592"
FMT2=SGRBG10_1X10/2592x1944
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
ps w | grep -E "CaptureFrame|rkaiq" | grep -v grep
echo "=== rec720_after done $(date)"
