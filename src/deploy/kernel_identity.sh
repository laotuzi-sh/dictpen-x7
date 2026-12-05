#!/bin/sh
OUT=/userdisk/diag/kernel_identity.txt
T=/userdisk/gc05a2build/kernel-develop-5.10
{
echo "== dmesg Linux version =="
dmesg | grep -m 3 -E 'Linux version|Booting Linux'
cat /proc/version
echo "== gc05 SCSI lines =="
grep -n 'SCSI' $T/.config | head -20
echo "== gc05 utsrelease =="
cat $T/include/generated/utsrelease.h 2>/dev/null
cat $T/include/config/kernel.release 2>/dev/null
echo "== gc05 vmlinux/System.map =="
ls -l $T/vmlinux $T/System.map $T/arch/arm64/boot/Image 2>/dev/null
echo "== gc05 vmlinux version string =="
strings $T/vmlinux 2>/dev/null | grep -m 3 'Linux version 5.10'
echo "== vendor module modinfo bes2600 =="
chroot /userdisk/alpine/root /usr/bin/objdump -s -j .modinfo /lib/modules/bes2600.ko 2>&1 | head -30
echo "== our sd_mod modinfo =="
chroot /userdisk/alpine/root /usr/bin/objdump -s -j .modinfo /userdisk/usbmods/sd_mod.ko 2>&1 | head -30
echo "== root /.config stat =="
ls -l /.config 2>&1
echo "== other kernel build dirs =="
find /userdisk -maxdepth 3 -name 'utsrelease.h' 2>/dev/null | head
find /userdisk -maxdepth 2 -type d -name '*kernel*' 2>/dev/null | head
} > $OUT 2>&1
sync
cat $OUT
