#!/bin/sh
OUT=/userdisk/diag/ikconfig.txt
{
echo "== images =="
ls -l --time-style=+%m-%d_%H:%M /userdisk/kbuild/Image* 2>/dev/null
echo "== partitions =="
cat /proc/partitions
grep -E 'mmcblk0p[0-9]+' /proc/cmdline
echo "== extract-ikconfig boot_b =="
cd /userdisk/kbuild/linux-5.10.160
sh scripts/extract-ikconfig /userdisk/kbuild/Image.boot_b > /userdisk/diag/config_boot_b.txt 2>/userdisk/diag/ikconfig_err_b.txt
echo "exit=$?"
wc -l /userdisk/diag/config_boot_b.txt
head -5 /userdisk/diag/config_boot_b.txt
cat /userdisk/diag/ikconfig_err_b.txt
if [ -f /userdisk/kbuild/Image.boot_a ]; then
  sh scripts/extract-ikconfig /userdisk/kbuild/Image.boot_a > /userdisk/diag/config_boot_a.txt 2>/userdisk/diag/ikconfig_err_a.txt
  echo "exit_a=$?"
  wc -l /userdisk/diag/config_boot_a.txt
fi
echo "== od search elv instruction f9401801 =="
od -A d -t x4 -v /userdisk/kbuild/Image.boot_b 2>/dev/null | grep -m 5 'f9401801' 
echo "== tools =="
which python3 python gcc 2>/dev/null
} > $OUT 2>&1
sync
cat $OUT
