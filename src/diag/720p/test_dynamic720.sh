#!/bin/sh
# 验证 3A 不重启时 2592 <-> 720p 动态切换是否出图
LOG=/userdisk/diag/dynamic720.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== dynamic720 start $(date)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1
echo "3a_pid=$(pidof rkaiq_3A_server)"
FMT=SGRBG10_1X10/1280x720
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=1280,height=720,pixelformat=NV12
echo "--- stream 720p (3A untouched)"
v4l2-ctl -d /dev/video29 --stream-mmap --stream-count=20 --stream-to=/userdisk/vidrec/dyn720.raw
ls -l /userdisk/vidrec/dyn720.raw
ffmpeg -hide_banner -f rawvideo -pix_fmt nv12 -s 1280x720 -i /userdisk/vidrec/dyn720.raw -vf signalstats,metadata=print:key=lavfi.signalstats.YAVG -frames:v 10 -f null - 2>&1 | tail -n 3
echo "--- restore 2592 (3A untouched)"
FMT2=SGRBG10_1X10/2592x1944
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
v4l2-ctl -d /dev/video29 --stream-mmap --stream-count=10 --stream-to=/userdisk/vidrec/dyn2592.raw
ls -l /userdisk/vidrec/dyn2592.raw
ffmpeg -hide_banner -f rawvideo -pix_fmt nv12 -s 640x480 -i /userdisk/vidrec/dyn2592.raw -vf signalstats,metadata=print:key=lavfi.signalstats.YAVG -frames:v 5 -f null - 2>&1 | tail -n 3
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
echo "=== dynamic720 done $(date)"
