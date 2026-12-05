#!/bin/sh
echo "== date =="
date
echo "== cmdline =="
cat /proc/cmdline
echo "== procs =="
ps | grep -E 'make|cc1|nr3' | grep -v grep
echo "== usb tree =="
ls /sys/bus/usb/devices/ 2>/dev/null
echo "== scsi devices =="
cat /proc/scsi/scsi 2>/dev/null
echo "== sd block =="
ls -l /dev/sd* 2>/dev/null
echo "== sys block =="
ls /sys/block/
echo "== usbmods =="
ls -l --time-style=+%H:%M:%S /userdisk/usbmods/*.ko
echo "== build log tail =="
tail -5 /userdisk/kbuild/nr3.log 2>/dev/null
tail -5 /userdisk/kbuild/build.log 2>/dev/null
echo "== pstore =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== guard =="
grep -n USB_GUARD /userdisk/kbuild/sysboot.sh 2>/dev/null | head -20
echo "== dmesg usb tail =="
dmesg | grep -iE 'usb-storage|scsi|sd |sd_' | tail -25
echo "== end =="
