#!/bin/sh
echo "== UPTIME =="
uptime
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== USB DEV =="
ls /sys/bus/usb/devices 2>/dev/null
echo "== SD =="
ls /dev/sd* 2>/dev/null || echo no-sd
echo "== BOOT LOG TAIL =="
tail -15 /userdisk/diag/boot.log 2>/dev/null
echo "== PSTORE =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== DMESG TAIL 60 =="
dmesg | tail -60
echo "== DONE =="
