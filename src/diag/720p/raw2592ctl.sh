#!/bin/sh
# 对照：2592 RAW 手工采集是否也产生 CSI CRC 错误
LOG=/userdisk/diag/raw2592ctl.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== raw2592ctl start $(date)"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 2
rm -f /tmp/.rkaiq_3A
ps w | grep rkaiq | grep -v grep
echo "--- crc count before"
dmesg | grep -c csi2-hw
FMT=SGRBG10_1X10/2592x1944
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
run v4l2-ctl -d /dev/video11 --set-fmt-video=width=2592,height=1944,pixelformat=BA10
v4l2-ctl -d /dev/video11 --get-fmt-video
echo "--- capture 2592 skip30 count10"
timeout 20 v4l2-ctl -d /dev/video11 --stream-mmap --stream-skip=30 --stream-count=10 --stream-to=/userdisk/vidrec/raw2592_ctrl.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/raw2592_ctrl.raw 2>/dev/null
echo "--- crc count after"
dmesg | grep -c csi2-hw
echo "--- dmesg tail"
dmesg | tail -15
echo "=== restore 3A"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
ps w | grep rkaiq | grep -v grep
echo "=== raw2592ctl done $(date)"
