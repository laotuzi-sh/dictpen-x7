#!/bin/sh
for f in sg_pool scsi_common scsi_mod sd_mod fat vfat exfat nls_cp437 usb-storage; do
  echo "-- $f"
  readelf -SW /userdisk/usbmods/$f.ko 2>/dev/null | grep this_module
  readelf -rW /userdisk/usbmods/$f.ko 2>/dev/null | grep -E "init_module|cleanup_module" | head -3
done
cat /proc/uptime
