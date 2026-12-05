#!/bin/sh
echo "== UPTIME =="
uptime
echo "== INSMOD PROCS =="
ps | grep -E 'insmod|usbtry' | grep -v grep
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== DMESG TAIL 40 =="
dmesg | tail -40
echo "== DONE =="
