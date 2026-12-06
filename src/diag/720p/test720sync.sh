#!/bin/sh
# 严格同步 AIQ 就绪后再取流，排除启动竞态
LOG=/userdisk/diag/test720sync.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== test720sync start $(date)"
run() { echo "+ $*"; "$@"; echo "rc=$?"; }
ystats() {
	echo -n "Ymean="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s "$2" -i "$1" -frames:v 1 -vf scale=1:1,format=gray -f rawvideo - 2>/dev/null | od -An -tu1
	echo "Ystats="
	ffmpeg -v error -f rawvideo -pix_fmt nv12 -s "$2" -i "$1" -frames:v 1 -vf signalstats,metadata=print:file=- -f null - 2>/dev/null | grep -E "YMIN|YMAX|YAVG"
}
SYSLOG=/userdata/syslog/messages
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
FMT=SGRBG10_1X10/1280x720
run media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
run media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
run media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
run v4l2-ctl -d /dev/video29 --set-fmt-video=width=1280,height=720,pixelformat=NV12
BEFORE=$(grep -c "media3: wait stream start event" $SYSLOG)
echo "before_count=$BEFORE"
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
i=0
while [ $i -lt 40 ]; do
	sleep 1
	i=$((i+1))
	NOW=$(grep -c "media3: wait stream start event" $SYSLOG)
	if [ "$NOW" -gt "$BEFORE" ]; then
		echo "aiq_ready_after=${i}s count=$NOW"
		break
	fi
done
ps w | grep rkaiq | grep -v grep
echo "=== stream A skip240 count1"
timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=240 --stream-count=1 --stream-to=/userdisk/vidrec/sync720_a.raw
echo cap_rc=$?
ls -l /userdisk/vidrec/sync720_a.raw 2>/dev/null
ystats /userdisk/vidrec/sync720_a.raw 1280x720
echo "=== stream B skip480 count1"
timeout 25 v4l2-ctl -d /dev/video29 --stream-mmap --stream-skip=480 --stream-count=1 --stream-to=/userdisk/vidrec/sync720_b.raw
echo cap_rc=$?
ystats /userdisk/vidrec/sync720_b.raw 1280x720
v4l2-ctl -d /dev/v4l-subdev7 --get-ctrl=exposure,analogue_gain
echo "=== aiq log since start"
grep rkaiq_3A $SYSLOG | tail -30
echo "crc=$(dmesg | grep -c csi2-hw)"
echo "=== restore 2592"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1
rm -f /tmp/.rkaiq_3A
FMT2=SGRBG10_1X10/2592x1944
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT2"']'
media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT2"']'
v4l2-ctl -d /dev/video29 --set-fmt-video=width=640,height=480,pixelformat=NV12
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
sleep 3
ps w | grep rkaiq | grep -v grep
echo "=== done $(date)"
