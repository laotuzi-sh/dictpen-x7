#!/bin/sh
# 实验：关闭 IQ 中 lsc_v2 后，720p 是否能出图（bind-mount 临时覆盖 /etc/iqfiles）
LOG=/userdisk/diag/iqlsc.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== iqlsc start $(date)"
IQ=/etc/iqfiles/gc05a2_default_default.json
NEW=/userdisk/iq/gc05a2_default_default_nolsc.json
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
echo "--- stream 720p skip240"
timeout 25 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=240 --stream-count=1 --stream-to=/userdisk/vidrec/lsc720.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/lsc720.raw 2>/dev/null
stat_y /userdisk/vidrec/lsc720.raw 1280x720
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain
echo "--- aiq tail"
grep rkaiq_3A /userdata/syslog/messages | tail -20
echo "--- alsc total"
grep -c ALSC /userdata/syslog/messages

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
echo "--- stream 2592->640x480 skip60"
timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=60 --stream-count=1 --stream-to=/userdisk/vidrec/lsc2592.raw
echo cap_rc=$?
stat_y /userdisk/vidrec/lsc2592.raw 640x480
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain

echo "=== cleanup: umount IQ, restart 3A with original IQ"
stop3a
umount "$IQ"; echo umount_rc=$?
wc -c "$IQ"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
ps w | grep rkaiq | grep -v grep
echo "=== iqlsc done $(date)"
