#!/bin/sh
# 用法: lsc720test.sh <要 bind-mount 到 /etc/iqfiles/gc05a2_default_default.json 的 IQ 文件>
LOG=/userdisk/diag/lsc720test.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== lsc720test start $(date) arg=$1"
IQ=/etc/iqfiles/gc05a2_default_default.json
NEW="$1"
[ -f "$NEW" ] || { echo "missing $NEW"; exit 1; }
mkdir -p /userdisk/iq
mount --bind "$NEW" "$IQ"; echo mount_rc=$?
wc -c "$IQ"
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
stat_y() {
	echo -n "Ymean="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s "$2" -i "$1" -frames:v 1 -vf scale=1:1,format=gray -f rawvideo - 2>/dev/null | od -An -tu1
}
stop3a() {
	start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
	killall rkaiq_3A_server 2>/dev/null
	sleep 1
	rm -f /tmp/.rkaiq_3A
}
stop3a
FMT=SGRBG10_1X10/1280x720
run media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
run v4l2-ctl -d /dev/video29 --set-fmt-video=width=1280,height=720,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 20
ps w | grep rkaiq | grep -v grep
ALSC_B=$(grep -c ALSC /userdata/syslog/messages)
echo "--- stream 720p skip240 alsc_before=$ALSC_B"
timeout 25 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=240 --stream-count=1 --stream-to=/userdisk/vidrec/lsc720b.raw
echo cap_rc=$?
stat_y /userdisk/vidrec/lsc720b.raw 1280x720
ALSC_A=$(grep -c ALSC /userdata/syslog/messages)
echo "alsc_after=$ALSC_A"
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain
echo "--- aiq tail"
grep rkaiq_3A /userdata/syslog/messages | tail -15

echo "=== restore 2592 regression"
stop3a
FMT2=SGRBG10_1X10/2592x1944
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
run v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 20
ps w | grep rkaiq | grep -v grep
timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=60 --stream-count=1 --stream-to=/userdisk/vidrec/lsc2592b.raw
echo cap_rc=$?
stat_y /userdisk/vidrec/lsc2592b.raw 640x480

echo "=== cleanup"
stop3a
umount "$IQ"; echo umount_rc=$?
wc -c "$IQ"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
ps w | grep rkaiq | grep -v grep
echo "=== done $(date)"
