#!/bin/sh
# 抓一帧 2592x1944 RAW(BA10)，用于判断传感器是否出图（与 ISP 输出无关）
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
sleep 1
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:SGRBG10_1X10/2592x1944]'
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:SGRBG10_1X10/2592x1944]'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:SGRBG10_1X10/2592x1944]'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:SGRBG10_1X10/2592x1944]'
v4l2-ctl -d /dev/video11 --set-fmt-video=width=2592,height=1944,pixelformat=BA10 2>&1
timeout 10 v4l2-ctl -d /dev/video11 --stream-mmap --stream-count=1 --stream-to=/userdisk/vidrec/raw2592.bin 2>&1
echo raw_rc=$?
ls -l /userdisk/vidrec/raw2592.bin
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
