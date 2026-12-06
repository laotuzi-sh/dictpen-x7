#!/bin/sh
# 对比测试：切回原厂 gc05a2 驱动，采一帧 pic，比较亮度（用于判断黑屏是否镜头遮挡）
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
sleep 1
echo 2-0037 > /sys/bus/i2c/drivers/gc05a2_720/unbind 2>/dev/null
sleep 1
echo 2-0037 > /sys/bus/i2c/drivers/gc05a2/bind 2>/dev/null
sleep 1
echo -n "driver="; basename "$(readlink /sys/bus/i2c/devices/2-0037/driver)"
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 2
timeout 8 v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12 --stream-mmap --stream-count=1 --stream-to=/userdisk/vidrec/frame_stock.raw
ls -l /userdisk/vidrec/frame_stock.raw
ffmpeg -v error -f rawvideo -pix_fmt nv12 -s 640x480 -i /userdisk/vidrec/frame_stock.raw -vf scale=8:8,format=gray -f rawvideo - 2>/dev/null | od -An -tu1 | head -2
