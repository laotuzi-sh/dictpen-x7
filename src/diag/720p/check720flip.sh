#!/bin/sh
# 确认 720p 取流期间 sensor 0x0101 的实际值（判断 720p 模式是否重置镜像位）
LOG=/userdisk/diag/check720flip.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== check720flip start $(date)"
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
echo "--- start 720p stream"
v4l2-ctl -d /dev/video29 --stream-mmap --stream-count=400 --stream-to=/dev/null &
VPID=$!
sleep 2
echo "--- regs during 720p stream (0x0100 / 0x0101)"
i2ctransfer -y -f 2 w2@0x37 0x01 0x00 r1
i2ctransfer -y -f 2 w2@0x37 0x01 0x01 r1
echo "crc_during=$(dmesg | grep -c csi2-hw)"
kill $VPID 2>/dev/null
wait $VPID 2>/dev/null
sleep 1
echo "--- after stream stop: 0x0101"
i2ctransfer -y -f 2 w2@0x37 0x01 0x01 r1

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
echo "=== check720flip done $(date)"
