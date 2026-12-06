#!/bin/sh
# 720p ISP 黑屏诊断：分阶段对比 2592/720、3A 开/关、720p 输出
LOG=/userdisk/diag/diag720.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== diag720 start $(date)"
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
cap() { # $1=file $2=WxH
	W=${2%x*}; H=${2#*x}
	echo "--- cap $1 ${W}x${H}"
	v4l2-ctl -d /dev/video29 --set-fmt-video=width=$W,height=$H,pixelformat=NV12 >/dev/null 2>&1
	echo setfmt_rc=$?
	timeout 12 v4l2-ctl -d /dev/video29 --stream-mmap --stream-count=5 --stream-to="$1"
	echo cap_rc=$?
	ls -l "$1" 2>/dev/null
	echo -n "Ymean="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s ${W}x${H} -i "$1" -frames:v 1 -vf scale=1:1,format=gray -f rawvideo - 2>/dev/null | od -An -tu1
	echo "Ystats="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s ${W}x${H} -i "$1" -frames:v 1 -vf signalstats,metadata=print:file=- -f null - 2>/dev/null | grep -E "YMIN|YMAX|YAVG"
}
echo "=== PHASE0 2592 sensor / 720p output / 3A running"
ps w | grep rkaiq | grep -v grep
cap /userdisk/vidrec/p0_720out_2592.raw 1280x720

echo "=== PHASE1 stop 3A, 2592 sensor / 720p output"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null; echo ssd_rc=$?
killall rkaiq_3A_server 2>/dev/null; echo ka_rc=$?
sleep 1
rm -f /tmp/.rkaiq_3A
ps w | grep rkaiq | grep -v grep
cap /userdisk/vidrec/p1_720out_2592_no3a.raw 1280x720

echo "=== PHASE2 switch sensor to 720p, 3A stopped"
FMT=SGRBG10_1X10/1280x720
run media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
echo "--- formats after switch"
media-ctl -p -d /dev/media1 | grep -A4 2-0037
media-ctl -p -d /dev/media1 | grep -A4 csi2-dphy3
media-ctl -p -d /dev/media3 | grep -A9 rkisp-isp-subdev
media-ctl -p -d /dev/media3 | grep -A4 rkcif-mipi-lvds2
v4l2-ctl -d /dev/video11 --get-fmt-video
cap /userdisk/vidrec/p2_720sensor_720out_no3a.raw 1280x720

echo "=== PHASE3 start 3A at 720p"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 5
ps w | grep rkaiq | grep -v grep
echo -n pidfile=; cat /tmp/.rkaiq_3A 2>/dev/null; echo
v4l2-ctl -d /dev/v4l-subdev7 --list-ctrls
cap /userdisk/vidrec/p3_720sensor_720out_3a.raw 1280x720
echo "--- media3 after 3A"
media-ctl -p -d /dev/media3 | grep -A9 rkisp-isp-subdev
echo "--- dmesg tail"
dmesg | tail -30

echo "=== PHASE4 stop 3A and restore 2592"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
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
cap /userdisk/vidrec/p4_restore_2592.raw 640x480
echo "=== diag720 done $(date)"
