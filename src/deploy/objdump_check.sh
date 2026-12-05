#!/bin/sh
OUT=/userdisk/diag/objdump_check.txt
mkdir -p /userdisk/alpine/root/userdisk
mount --bind /userdisk /userdisk/alpine/root/userdisk 2>/dev/null
BASE=$(grep -E ' _text$' /proc/kallsyms | cut -d' ' -f1)
{
echo "== text base == $BASE"
echo "== module sd_probe disasm stores =="
chroot /userdisk/alpine/root /usr/bin/objdump -d /userdisk/usbmods/sd_mod.ko > /userdisk/diag/sdmod_disasm.txt 2>&1
sed -n '/<sd_probe>:/,/^$/p' /userdisk/diag/sdmod_disasm.txt > /userdisk/diag/sdprobe_disasm.txt
wc -l /userdisk/diag/sdprobe_disasm.txt
grep -nE 'bl.*device_add_disk|str .*\[x[0-9]+, #[0-9a-fx]+\]' /userdisk/diag/sdprobe_disasm.txt | tail -30
echo "== kernel __device_add_disk =="
chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=0x$BASE --start-address=0xffffffc0082e1200 --stop-address=0xffffffc0082e12a0 /userdisk/kbuild/Image.boot_b 2>&1 | tail -50
} > $OUT 2>&1
sync
cat $OUT
