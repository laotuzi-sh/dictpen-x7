#!/bin/sh
OUT=/userdisk/diag/part_to_disk.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
{
echo "== part_to_disk 0x82df850 (expect sub #part0_offset) =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082df850 --stop-address=0xffffffc0082df890 $IMG 2>&1 | tail -20
echo "== disk_check_events 0x82e0994 =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e0994 --stop-address=0xffffffc0082e0a40 $IMG 2>&1 | tail -70
echo "== disk_block_events 0x82e1a84 =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=0xffffffc0082e1a84 --stop-address=0xffffffc0082e1b00 $IMG 2>&1 | tail -40
} > $OUT 2>&1
sync
cat $OUT
