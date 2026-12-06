#!/bin/sh
cd /userdisk/usbmods || exit 9
echo "== PRE =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|scsi_mod|sd_mod|scsi_common|sg_pool)$' | tr '\n' ' '; echo
echo "== LOAD =="
for m in sg_pool scsi_common scsi_mod sd_mod; do
  insmod ./$m.ko
  rc=$?
  echo "insmod $m rc=$rc"
  if [ $rc -ne 0 ]; then dmesg | tail -6; echo ABORT; exit 1; fi
done
echo "== TRIGGER USB STORAGE =="
insmod ./usb-storage.ko
echo "insmod usb-storage rc=$?"
sleep 5
echo "== DMESG TAIL =="
dmesg | tail -35
echo "== DEV =="
ls -l /dev/sd* 2>/dev/null || echo "no /dev/sd*"
tail -8 /proc/partitions
