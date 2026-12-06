#!/bin/sh
# 测量重启 3A + 切模式到首帧的耗时（模拟相机 App 录像切换时序）
LOG=/userdisk/diag/pipe_switch_timing.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== timing start $(date)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "guards=$CF_GUARDS"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1

now_ms() { cut -d' ' -f1 /proc/uptime | awk '{printf "%d", $1*1000}'; }

set_mode() {
  if [ "$1" = 1 ]; then FMT=SGRBG10_1X10/1280x720; W=1280; H=720; else FMT=SGRBG10_1X10/2592x1944; W=2592; H=1944; fi
  media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]'
  media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:'"$FMT"']'
  media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:'"$FMT"']'
  media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:'"$FMT"']'
  media-ctl -d /dev/media3 --set-v4l2 '"rkcif-mipi-lvds2":0[fmt:'"$FMT"']'
  media-ctl -d /dev/media3 --set-v4l2 '"rkisp-isp-subdev":0[fmt:'"$FMT"']'
  v4l2-ctl -d /dev/video29 --set-fmt-video=width=$W,height=$H,pixelformat=NV12
}

test_mode() {
  echo "--- mode=$1"
  start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
  killall rkaiq_3A_server 2>/dev/null
  sleep 0.5
  rm -f /tmp/.rkaiq_3A
  set_mode $1
  T0=$(now_ms)
  setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
  timeout 20 v4l2-ctl -d /dev/video29 --stream-mmap --stream-count=3 --stream-to=/tmp/t.raw
  RC=$?
  T1=$(now_ms)
  echo "mode=$1 rc=$RC elapsed_ms=$((T1-T0)) size=$(stat -c %s /tmp/t.raw 2>/dev/null)"
  rm -f /tmp/t.raw
}

test_mode 1
sleep 1
test_mode 0

echo "--- restore"
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 0.5
rm -f /tmp/.rkaiq_3A
set_mode 0
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
ps w | grep -E "CaptureFrame|rkaiq" | grep -v grep
echo "=== timing done $(date)"
