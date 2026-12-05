#!/bin/sh
OUT=/userdisk/diag/find_kernel.txt
{
echo "== _stext =="
grep -w '_stext' /proc/kallsyms
echo "== heads p6 p7 p8 =="
for p in 6 7 8; do
  echo "-- p$p --"
  dd if=/dev/mmcblk0p$p bs=64 count=1 2>/dev/null | od -A d -t x4 -v | head -4
done
echo "== files named Image* =="
ls -l /boot 2>/dev/null
find / -maxdepth 4 -name 'Image*' -type f 2>/dev/null | grep -v userdisk/alpine | head -20
echo "== Image.boot_a head =="
od -A d -t x4 -v /userdisk/kbuild/Image.boot_a 2>/dev/null | head -6
echo "== check ARM64 magic at 0x38 in boot_a =="
dd if=/userdisk/kbuild/Image.boot_a bs=1 skip=56 count=8 2>/dev/null | od -c
echo "== p6/p7 ARM64 magic at 0x38 =="
for p in 6 7 8; do
  echo "-- p$p --"
  dd if=/dev/mmcblk0p$p bs=1 skip=56 count=8 2>/dev/null | od -c
done
} > $OUT 2>&1
sync
cat $OUT
