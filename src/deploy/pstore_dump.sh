#!/bin/sh
echo "== UPTIME =="
uptime
echo "== PSTORE =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== RAMOOPS0 (last 120 lines) =="
for f in /sys/fs/pstore/dmesg-ramoops-0; do
  [ -f "$f" ] || continue
  echo "--- $f"
  tail -120 "$f"
done
echo "== RAMOOPS1 (last 60 lines) =="
for f in /sys/fs/pstore/dmesg-ramoops-1; do
  [ -f "$f" ] || continue
  echo "--- $f"
  tail -60 "$f"
done
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== DONE =="
