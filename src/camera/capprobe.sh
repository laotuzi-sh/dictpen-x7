#!/bin/sh
# 只读能力画像：不设置格式、不启动流
echo "=== DEVICES ==="
v4l2-ctl --list-devices 2>&1
echo "=== VIDEO29 FORMATS ==="
v4l2-ctl -d /dev/video29 --list-formats-ext 2>&1
echo "=== VIDEO29 CURRENT FMT ==="
v4l2-ctl -d /dev/video29 --get-fmt-video 2>&1
echo "=== VIDEO29 PARM ==="
v4l2-ctl -d /dev/video29 --get-parm 2>&1
echo "=== VIDEO29 CAPS ==="
v4l2-ctl -d /dev/video29 --all 2>&1 | sed -n '1,40p'
echo "=== MEDIA TOPOLOGY ==="
media-ctl -p 2>&1 | sed -n '1,220p'
echo "=== SUBDEV LIST ==="
for d in /dev/v4l-subdev*; do
  [ -e "$d" ] || continue
  echo "--- $d"
  v4l2-ctl -d "$d" --list-ctrls 2>&1 | sed -n '1,25p'
done
