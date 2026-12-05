#!/bin/sh
echo "== BOOT LOG =="
tail -12 /userdisk/diag/boot.log 2>/dev/null
echo "== SKIP LOGIN =="
ls -l /userdisk/skip_re/skip_login.sh /userdisk/skip_re/sysboot.sh
echo "== LOAD MODULES =="
sh /userdisk/kbuild/usbmods_load.sh
sleep 3
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== SCSI HOST =="
ls -d /sys/class/scsi_host/* 2>/dev/null || echo no-host
echo "== BLOCK SD =="
ls /dev/sd* 2>/dev/null || echo no-sd
echo "== DMESG USB/SCSI =="
dmesg | grep -iE 'usb-storage|scsi host|scsi [0-9]|sd [0-9]|Direct-Access|New USB device|usb 1-1' | tail -20
echo "== WATCH LOG =="
tail -8 /userdisk/diag/usbmount.log 2>/dev/null
echo "== MOUNTS =="
grep /userdisk/usb /proc/mounts 2>/dev/null
echo "== DONE =="
