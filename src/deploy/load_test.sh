#!/bin/sh
echo "== LOAD $(date +%H:%M:%S) =="
sh /userdisk/kbuild/usbmods_load.sh
echo "== WAIT SCAN =="
sleep 6
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== SCSI HOST =="
ls -d /sys/class/scsi_host/* 2>/dev/null || echo no-host
echo "== BLOCK =="
ls /dev/sd* 2>/dev/null || echo no-sd
echo "== DMESG =="
dmesg | tail -30
echo "== MOUNTS =="
grep /userdisk/usb /proc/mounts 2>/dev/null || echo no-mount
echo "== WATCHLOG =="
tail -8 /userdisk/diag/usbmount.log 2>/dev/null
echo "== DONE =="
