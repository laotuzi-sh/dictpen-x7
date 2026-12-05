#!/bin/sh
MOD=/userdisk/usbmods
echo "=== RMMOD OLD ==="
for m in usb_storage uas sd_mod scsi_mod scsi_common sg_pool exfat vfat fat nls_cp437; do
  rmmod $m 2>/dev/null && echo "rmmod $m"
done
echo "=== INSMOD ==="
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb_storage; do
  insmod $MOD/$m.ko 2>/tmp/ins.err && echo "OK  $m" || { echo "FAIL $m: $(cat /tmp/ins.err)"; }
done
echo "=== MODULES ==="
cat /proc/modules
echo "=== FILESYSTEMS ==="
cat /proc/filesystems
echo "=== SCSI_HOST ==="
ls /sys/class/scsi_host 2>/dev/null || echo none
echo "=== PARTITIONS ==="
cat /proc/partitions
echo "=== DMESG_TAIL ==="
dmesg | tail -40
