#!/bin/sh
# 干净测试 fat/vfat 注册
for m in vfat fat; do rmmod $m 2>/dev/null; done
echo "--- before ---"
grep -iE "fat" /proc/filesystems || echo none
insmod /userdisk/usbmods/fat.ko
echo "fat rc=$?"
grep -iE "fat" /proc/filesystems || echo no-fat
insmod /userdisk/usbmods/vfat.ko
echo "vfat rc=$?"
grep -iE "vfat|msdos" /proc/filesystems || echo no-vfat
dmesg | tail -4
echo "--- mount test ---"
mount -t vfat /dev/ram0 /userdisk/mnt 2>&1
echo "mount rc=$?"
dmesg | tail -3
