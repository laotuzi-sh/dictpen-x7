#!/bin/sh
OUT=/userdisk/diag/offset_check.txt
{
echo "== kallsyms =="
grep -E ' (__device_add_disk|elevator_init_mq|elv_support_iosched|device_add_disk)$' /proc/kallsyms
echo "== sd_format_disk_name source =="
sed -n '/static int sd_format_disk_name/,/^}/p' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c
echo "== chroot check =="
ls /userdisk/alpine/root/usr/bin/objdump 2>&1
ls /userdisk/alpine/root/userdisk 2>&1 | head -3
mount | grep alpine
} > $OUT 2>&1
sync
cat $OUT
