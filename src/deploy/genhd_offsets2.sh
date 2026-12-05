#!/bin/sh
OUT=/userdisk/diag/genhd_offsets2.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
mkdir -p /userdisk/alpine/root/userdisk
mount --bind /userdisk /userdisk/alpine/root/userdisk 2>/dev/null
{
echo "== mount check =="
ls /userdisk/alpine/root/userdisk/boot/Image
echo "== blk_alloc_devt candidate 0x82e115c =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e115c --stop-address=0xffffffc0082e1200 $IMG 2>&1 | tail -45
echo "== __device_add_disk full =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e15a0 $IMG 2>&1 | tail -230
echo "== vendor modules dir =="
ls -d /vendor/lib/modules /usr/lib/modules /oem/lib/modules 2>/dev/null
echo "== vermagic vendor =="
tr '\0' '\n' < /vendor/lib/modules/bes2600.ko 2>/dev/null | grep -m2 vermagic
echo "== vermagic ours =="
tr '\0' '\n' < /userdisk/usbmods/sd_mod.ko | grep -m2 vermagic
} > $OUT 2>&1
sync
cat $OUT
