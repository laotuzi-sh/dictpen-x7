#!/bin/sh
# 切换 gc05a2 到 1280x720（60fps 模式）并配置 ISP 链路，重启 3A
W=${1:-1280}
H=${2:-720}
if [ "$W" = "2592" ]; then W=2592; H=1944; fi
FMT="SGRBG10_1X10/${W}x${H}"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
sleep 1
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
media-ctl -d /dev/media1 --set-v4l2 "\"m01_b_gc05a2 2-0037\":0[fmt:${FMT}]"
media-ctl -d /dev/media1 --set-v4l2 "\"rockchip-csi2-dphy3\":0[fmt:${FMT}]"
media-ctl -d /dev/media1 --set-v4l2 "\"rockchip-mipi-csi2\":0[fmt:${FMT}]"
media-ctl -d /dev/media1 --set-v4l2 "\"rockchip-mipi-csi2\":1[fmt:${FMT}]"
media-ctl -d /dev/media3 --set-v4l2 "\"rkcif-mipi-lvds2\":0[fmt:${FMT}]"
media-ctl -d /dev/media3 --set-v4l2 "\"rkisp-isp-subdev\":0[fmt:${FMT}]"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 2
echo "SWITCHED ${W}x${H}"
media-ctl -p -d /dev/media3 2>/dev/null | grep -A3 rkisp-isp-subdev | head -5
