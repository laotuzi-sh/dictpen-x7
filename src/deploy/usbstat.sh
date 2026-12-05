#!/bin/sh
echo "=== USB DEVICES ==="
for d in /sys/bus/usb/devices/*; do
  if [ -f "$d/idVendor" ]; then
    echo "$d $(cat "$d/idVendor"):$(cat "$d/idProduct") $(cat "$d/product" 2>/dev/null)"
  fi
done
echo "=== SCSI HOST ==="
ls /sys/class/scsi_host 2>/dev/null || echo no-host
echo "=== BLOCK ==="
ls /sys/class/block 2>/dev/null | grep -E "^sd" || echo no-sd
tail -5 /proc/partitions
echo "=== DMESG ==="
dmesg | grep -iE "usb-storage|scsi host|sd [0-9]|New USB|dwc3" | tail -12
