#!/bin/sh
# 检查 720p 下 ISP readback 各节点格式（video11/video33/video32/video29）
LOG=/userdisk/diag/fmt720.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== fmt720 start $(date)"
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
ps w | grep rkaiq | grep -v grep
echo "=== formats after 3A start"
echo "--- video11"; v4l2-ctl -d /dev/video11 --get-fmt-video
echo "--- video33"; v4l2-ctl -d /dev/video33 --get-fmt-video
echo "--- video32"; v4l2-ctl -d /dev/video32 --get-fmt-video
echo "--- video29"; v4l2-ctl -d /dev/video29 --get-fmt-video
echo "=== media3 pads"
media-ctl -p -d /dev/media3 | grep -A3 rkisp_rawrd2_s
media-ctl -p -d /dev/media3 | grep -A9 rkisp-isp-subdev
media-ctl -p -d /dev/media3 | grep -A3 rkcif-mipi-lvds2
echo "=== debugfs"
ls /sys/kernel/debug | grep -i isp
echo "=== stream test"
timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=60 --stream-count=10 --stream-to=/userdisk/vidrec/fmt720_isp.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/fmt720_isp.raw 2>/dev/null
echo -n "Ymean="
ffmpeg -v error -f rawvideo -pix_fmt nv12 -s 1280x720 -i /userdisk/vidrec/fmt720_isp.raw -frames:v 1 -vf scale=1:1,format=gray -f rawvideo - 2>/dev/null | od -An -tu1
echo "=== formats after stream"
echo "--- video11"; v4l2-ctl -d /dev/video11 --get-fmt-video
echo "--- video33"; v4l2-ctl -d /dev/video33 --get-fmt-video
echo "crc=$(dmesg | grep -c csi2-hw)"
echo "=== restore 2592"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
FMT2=SGRBG10_1X10/2592x1944
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
echo "=== fmt720 done $(date)"
