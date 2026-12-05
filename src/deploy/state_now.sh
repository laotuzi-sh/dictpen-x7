#!/bin/sh
echo "== UP =="
uptime
echo "== USB =="
ls /sys/bus/usb/devices
for f in /sys/bus/usb/devices/*/bInterfaceClass; do [ -f "$f" ] && echo "$f=$(cat $f)"; done
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|scsi_mod|sd_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== BOOTLOG =="
tail -8 /userdisk/diag/boot.log
echo "== DONE =="
