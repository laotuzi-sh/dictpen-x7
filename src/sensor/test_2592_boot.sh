#!/bin/sh
# 换绑 gc05a2_720 后回归原厂默认模式 2592x1944@30（停 3A/CaptureFrame -> 配管线 -> 取 60 帧 -> 恢复）
LOG=/userdisk/diag/boot.log
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
sleep 1

media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:SGRBG10_1X10/2592x1944]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:SGRBG10_1X10/2592x1944]' 2>&1
v4l2-ctl -d /dev/video11 --set-fmt-video=width=2592,height=1944,pixelformat=BA10 2>&1

T0=$(cut -d' ' -f1 /proc/uptime)
timeout 30 v4l2-ctl -d /dev/video11 --stream-mmap=4 --stream-count=60 --stream-to=/dev/null 2>&1
RC=$?
T1=$(cut -d' ' -f1 /proc/uptime)
awk -v a=$T0 -v b=$T1 -v rc=$RC 'BEGIN{d=b-a; if(d<=0)d=0.001; printf "RESULT rc=%s elapsed=%.2fs fps=%.2f\n", rc, d, 60/d}'
echo "$(date) test2592_boot: rc=$RC" >> "$LOG"

for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
echo TEST2592_BOOT_DONE
