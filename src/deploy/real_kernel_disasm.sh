#!/bin/sh
OUT=/userdisk/diag/real_kernel_disasm.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108800
{
echo "== images md5/size =="
md5sum $IMG /userdisk/kbuild/Image.boot_a
ls -l $IMG /userdisk/kbuild/Image.boot_a
echo "== head of /userdisk/boot/Image =="
od -A d -t x4 -v $IMG 2>/dev/null | head -5
echo "== elv_support_iosched sanity =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082cd9b4 --stop-address=0xffffffc0082cd9e4 $IMG 2>&1 | tail -15
echo "== __device_add_disk =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e1260 $IMG 2>&1 | tail -35
echo "== elevator_init_mq first 0x40 =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082ce66c --stop-address=0xffffffc0082ce6ac $IMG 2>&1 | tail -20
} > $OUT 2>&1
sync
cat $OUT
