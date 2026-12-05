#!/bin/sh
OUT=/userdisk/diag/real_offset.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
{
echo "== elv_support_iosched verify (expect f9401801) =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082cd9b4 --stop-address=0xffffffc0082cd9e4 $IMG 2>&1 | tail -15
echo "== __device_add_disk =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e1258 $IMG 2>&1 | tail -30
echo "== elevator_init_mq head =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082ce66c --stop-address=0xffffffc0082ce6a4 $IMG 2>&1 | tail -18
} > $OUT 2>&1
sync
cat $OUT
