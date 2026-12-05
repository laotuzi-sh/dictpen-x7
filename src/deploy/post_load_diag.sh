#!/bin/sh
echo "== UP =="
uptime
echo "== PSTORE =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== OOPS HEAD =="
for f in /sys/fs/pstore/dmesg-ramoops-0; do
  [ -f "$f" ] || continue
  grep -aE 'Unable to handle|pc :|lr :|Comm:|Call trace|sd_probe|usb_stor|scsi' "$f" | head -20
done
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== GUARD =="
grep -c USB_GUARD /userdisk/skip_re/sysboot.sh
echo "== DONE =="
