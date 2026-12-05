#!/bin/sh
# 二分测试准备：卸载 sd_mod，挂持久 dmesg 抓取
echo "== BEFORE =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
rmmod sd_mod 2>&1 && echo "SDMOD_RM_OK" || echo "SDMOD_RM_FAIL"
sleep 1
echo "== AFTER =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
# 持久 dmesg 抓取（写 eMMC，重启后仍在）
pkill -f 'dmesg -w' 2>/dev/null
: > /userdisk/diag/usb_dmesg.log
setsid sh -c 'dmesg -w >> /userdisk/diag/usb_dmesg.log 2>&1' </dev/null >/dev/null 2>&1 &
sleep 1
pgrep -af 'dmesg -w'
echo "== ARMED =="
