#!/bin/sh
OUT=/userdisk/diag/kernel_offset.txt
mkdir -p /userdisk/alpine/root/userdisk
mount --bind /userdisk /userdisk/alpine/root/userdisk 2>/dev/null
{
echo "== sanity: elv_support_iosched at 0xffffffc0082cd9b4 (expect f9401801) =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc0082cd9b4 --stop-address=0xffffffc0082cd9e0 /userdisk/kbuild/Image.boot_b 2>&1 | tail -15
echo "== __device_add_disk 0xffffffc0082e1200 .. +0x80 =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e1280 /userdisk/kbuild/Image.boot_b 2>&1 | tail -40
echo "== elevator_init_mq prologue =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc0082ce66c --stop-address=0xffffffc0082ce6a0 /userdisk/kbuild/Image.boot_b 2>&1 | tail -20
} > $OUT 2>&1
sync
cat $OUT
