#!/bin/sh
echo "### /proc/mpp_service/supports-device"
cat /proc/mpp_service/supports-device 2>&1
echo
echo "### /proc/mpp_service 目录"
ls -l /proc/mpp_service 2>&1 | head -30
echo
echo "### 已存在的 h264bench / mpp_probe 程序"
ls -l /userdisk/cam/h264bench /userdisk/bin/*h264* /userdisk/bin/*mpp* 2>&1
echo
echo "### /userdisk/videos 中 h264 产物"
ls -l /userdisk/videos/*.h264 2>&1
echo
echo "### /proc/mpp_service 下每个 load 文件（只读）"
for f in /proc/mpp_service/load_*; do echo "-- $f"; cat "$f" 2>/dev/null | head -3; done
