#!/bin/sh
echo "== RELOAD =="
rmmod sd_mod 2>&1 && echo RM_OK || echo RM_FAIL
insmod /userdisk/usbmods/sd_mod.ko 2>&1 && echo INS_OK || echo INS_FAIL
sleep 4
echo "== BLOCK =="
ls /dev/sd* 2>/dev/null || echo no-sd
echo "== SYS BLOCK =="
ls /sys/block 2>/dev/null
echo "== DMESG =="
dmesg | tail -20
echo "== MOUNTS =="
grep /userdisk/usb /proc/mounts 2>/dev/null || echo no-mount
echo "== WATCHLOG =="
tail -6 /userdisk/diag/usbmount.log 2>/dev/null
echo "== DONE =="
