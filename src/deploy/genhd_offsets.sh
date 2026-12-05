#!/bin/sh
OUT=/userdisk/diag/genhd_offsets.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
{
echo "== blk_alloc_devt candidate 0x82e115c =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e115c --stop-address=0xffffffc0082e1200 $IMG 2>&1 | tail -45
echo "== __device_add_disk full =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e15a0 $IMG 2>&1 | tail -230
echo "== vermagic vendor bes2600 =="
grep -a -o 'vermagic=[^ ]*' /lib/modules/bes2600.ko | head -2
echo "== vermagic ours =="
grep -a -o 'vermagic=[^ ]*' /userdisk/usbmods/sd_mod.ko | head -2
echo "== cam/build_cam =="
ls /userdisk/cam /userdisk/build_cam 2>/dev/null | head -20
} > $OUT 2>&1
sync
cat $OUT
