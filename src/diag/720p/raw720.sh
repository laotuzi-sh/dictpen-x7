#!/bin/sh
# 720p RAW 内容诊断：3A 停止后直接抓 rkcif BA10，判断 sensor 720p 输出是否为黑
LOG=/userdisk/diag/raw720.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== raw720 start $(date)"
v4l2-ctl --help 2>&1 | grep stream-skip
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
echo "--- procs"
ps w | grep rkaiq | grep -v grep
FMT=SGRBG10_1X10/1280x720
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
run media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
media-ctl -p -d /dev/media1 | grep -A4 2-0037
run v4l2-ctl -d /dev/video11 --set-fmt-video=width=1280,height=720,pixelformat=BA10
v4l2-ctl -d /dev/video11 --get-fmt-video
echo "--- capture skip120 count10"
timeout 20 v4l2-ctl -d /dev/video11 --stream-mmap --stream-skip=120 --stream-count=10 --stream-to=/userdisk/vidrec/raw720.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/raw720.raw 2>/dev/null
echo "--- capture first 10 (no skip) for comparison"
timeout 20 v4l2-ctl -d /dev/video11 --stream-mmap --stream-count=10 --stream-to=/userdisk/vidrec/raw720_first.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/raw720_first.raw 2>/dev/null
echo "--- dmesg"
dmesg | tail -25
echo "=== restore 2592 + 3A"
FMT2=SGRBG10_1X10/2592x1944
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
ps w | grep rkaiq | grep -v grep
echo "=== raw720 done $(date)"
