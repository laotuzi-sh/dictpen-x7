#!/bin/sh
# 换绑 gc05a2_720 后，使能 sensor -> csi2-dphy3 链路（ISP 路径必需）
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:SGRBG10_1X10/2592x1944]'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:SGRBG10_1X10/2592x1944]'
media-ctl -p -d /dev/media1 2>/dev/null | grep -A6 m01_b | head -10
