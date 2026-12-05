#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
echo "== UP =="
uptime
echo "== AUTOCONF =="
grep -n 'CONFIG_NR_CPUS' /userdisk/kbuild/linux-5.10.160/include/generated/autoconf.h
echo "== MOD BUILD TIMES =="
ls -l /userdisk/kbuild/linux-5.10.160/drivers/usb/storage/usb-storage.ko /userdisk/kbuild/linux-5.10.160/drivers/scsi/scsi_mod.ko /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd_mod.ko /userdisk/usbmods/usb-storage.ko
echo "== QUEUE CONST (built) =="
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin; objdump -dr /userdisk/kbuild/linux-5.10.160/drivers/usb/storage/usb-storage.ko 2>/dev/null | grep -B10 "bl.*queue_delayed_work_on" | grep -E "mov[[:space:]]+w0|add[[:space:]]+x2"'
echo "== QUEUE CONST (deployed) =="
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin; objdump -dr /userdisk/usbmods/usb-storage.ko 2>/dev/null | grep -B10 "bl.*queue_delayed_work_on" | grep -E "mov[[:space:]]+w0|add[[:space:]]+x2"'
echo "== GUARD/MODS =="
grep -c USB_GUARD /userdisk/skip_re/sysboot.sh
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|scsi_mod|sd_mod)$' | tr '\n' ' '
echo
echo "== PSTORE =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== DONE =="
