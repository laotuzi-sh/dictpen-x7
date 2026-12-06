#!/bin/sh
# 只读采集脚本：在设备上由 sh -s 通过 stdin 执行，不落盘任何文件
echo "### uname -a"
uname -a
echo
echo "### cat /proc/device-tree/model"
cat /proc/device-tree/model 2>&1
echo
echo
echo "### head -20 /proc/cpuinfo"
head -20 /proc/cpuinfo
echo
echo "### ls -l /dev/rkvenc /dev/mpp_service /dev/rkvdec"
ls -l /dev/rkvenc /dev/mpp_service /dev/rkvdec 2>&1
echo "ls_exit=$?"
echo
echo "### cat /proc/devices | grep -iE 'venc|mpp|rkvdec'"
cat /proc/devices | grep -iE 'venc|mpp|rkvdec'
echo "grep_exit=$?"
echo
echo "### ls -l /dev | grep -iE 'venc|mpp|rkvdec|rga'"
ls -l /dev | grep -iE 'venc|mpp|rkvdec|rga'
echo
echo "### ls /dev/mpp* /dev/rk*"
ls -d /dev/mpp* /dev/rk* 2>&1
echo
echo "### lsmod | grep -iE 'venc|mpp|rkvdec|rga'"
lsmod | grep -iE 'venc|mpp|rkvdec|rga'
echo "lsmod_grep_exit=$?"
echo
echo "### find /sys -maxdepth 6 -iname '*venc*'"
find /sys -maxdepth 6 -iname '*venc*' 2>/dev/null | head -20
echo
echo "### /bin/mpp_info_test"
/bin/mpp_info_test 2>&1
echo "mpp_info_exit=$?"
echo
echo "### open /dev/mpp_service (只打开不写入)"
head -c 0 /dev/mpp_service > /dev/null
echo "open_exit=$?"
echo
echo "### dmesg | grep -iE 'venc|mpp|rkvdec|h264'"
dmesg 2>&1 | grep -iE 'venc|mpp|rkvdec|h264'
echo
echo "### ls -l /bin/mpi_enc_test /bin/mpp_info_test /usr/lib/librockchip_mpp.so*"
ls -l /bin/mpi_enc_test /bin/mpp_info_test /usr/lib/librockchip_mpp.so* 2>&1
echo
echo "### strings /usr/lib/librockchip_mpp.so.0 | grep -iE 'rkvenc|rk3562'"
strings /usr/lib/librockchip_mpp.so.0 2>/dev/null | grep -iE 'rkvenc|rk3562' | head -10
