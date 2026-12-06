#!/bin/sh
echo "### /proc/mpp_service/version"
cat /proc/mpp_service/version 2>&1
echo
echo "### /proc/mpp_service/sessions-summary"
cat /proc/mpp_service/sessions-summary 2>&1
echo
echo "### grep -iE 'mpp|h264|venc|encode' /userdisk/diag/*.log (tail 40)"
grep -iE 'mpp|h264|venc|encod' /userdisk/diag/*.log 2>/dev/null | tail -40
echo
echo "### /userdisk/cam/h264bench 是否存在 + 文件类型"
ls -l /userdisk/cam/h264bench
file /userdisk/cam/h264bench 2>/dev/null || true
echo
echo "### 现有 h264 产物头部字节（判断是否为裸 H.264 码流）"
od -An -tx1 -N 16 /userdisk/videos/VID_20261128_185426_577.h264 2>&1
