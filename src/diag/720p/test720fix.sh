#!/bin/sh
# 修复后验证：720p ISP 稳态画面 + 720p RAW CRC + 2592 回归
LOG=/userdisk/diag/test720fix.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== test720fix start $(date)"
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
ystats() {
	echo -n "Ymean="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s "$2" -i "$1" -frames:v 1 -vf scale=1:1,format=gray -f rawvideo - 2>/dev/null | od -An -tu1
	echo "Ystats="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s "$2" -i "$1" -frames:v 1 -vf signalstats,metadata=print:file=- -f null - 2>/dev/null | grep -E "YMIN|YMAX|YAVG"
}

echo "=== A. switch to 720p"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
ps w | grep rkaiq | grep -v grep
FMT=SGRBG10_1X10/1280x720
run media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
run v4l2-ctl -d /dev/video29 --set-fmt-video=width=1280,height=720,pixelformat=NV12
echo "crc_before_isp=$(dmesg | grep -c csi2-hw)"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 5
ps w | grep rkaiq | grep -v grep
echo "--- capture isp 720p skip120 count20"
timeout 25 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=120 --stream-count=20 --stream-to=/userdisk/vidrec/fix720_isp.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/fix720_isp.raw 2>/dev/null
ystats /userdisk/vidrec/fix720_isp.raw 1280x720
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain
echo "crc_after_isp=$(dmesg | grep -c csi2-hw)"

echo "=== B. 720p RAW CRC check"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
run v4l2-ctl -d /dev/video11 --set-fmt-video=width=1280,height=720,pixelformat=BA10
echo "crc_before_raw=$(dmesg | grep -c csi2-hw)"
timeout 20 v4l2-ctl -d /dev/video11 --stream-mmap --stream-skip=60 --stream-count=5 --stream-to=/userdisk/vidrec/fix720_raw.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/fix720_raw.raw 2>/dev/null
echo "crc_after_raw=$(dmesg | grep -c csi2-hw)"
dmesg | tail -8

echo "=== C. restore 2592 + regression"
FMT2=SGRBG10_1X10/2592x1944
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
run v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 5
ps w | grep rkaiq | grep -v grep
echo "--- capture isp 2592->640x480 skip60 count10"
timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=60 --stream-count=10 --stream-to=/userdisk/vidrec/fix2592_isp.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/fix2592_isp.raw 2>/dev/null
ystats /userdisk/vidrec/fix2592_isp.raw 640x480
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain
echo "crc_after_2592=$(dmesg | grep -c csi2-hw)"
echo "=== test720fix done $(date)"
