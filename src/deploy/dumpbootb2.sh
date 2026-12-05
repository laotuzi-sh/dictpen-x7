#!/bin/sh
echo "== UPTIME/MODS =="
uptime
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|scsi_mod|sd_mod)$' | tr '\n' ' '
echo
echo "== GUARD =="
grep -n 'USB_GUARD' /userdisk/skip_re/sysboot.sh
echo "== DD BOOT_B =="
dd if=/dev/mmcblk0p7 of=/userdisk/kbuild/Image.boot_b bs=1M 2>/dev/null
sync
md5sum /userdisk/kbuild/Image.boot_a /userdisk/kbuild/Image.boot_b
ls -l /userdisk/kbuild/Image.boot_b
