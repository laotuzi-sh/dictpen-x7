#!/bin/sh
OUT=/userdisk/diag/find_real_tree.txt
{
echo "== /userdisk/kernel =="
ls -la /userdisk/kernel | head -40
find /userdisk/kernel -maxdepth 2 -name '.config' -o -maxdepth 2 -name 'autoconf.h' -o -maxdepth 2 -name 'Makefile' 2>/dev/null | head -10
echo "== search configs with 10.3.1 / aarch64-none =="
grep -rl 'aarch64-none-linux-gnu' /userdisk --include='.config' --include='autoconf.h' --include='auto.conf' 2>/dev/null | head -10
echo "== all autoconf.h with NR_CPUS =="
for f in $(find /userdisk -name 'autoconf.h' -not -path '*/alpine/*' 2>/dev/null); do
  echo "-- $f --"
  grep -m1 'CONFIG_NR_CPUS ' $f
done
echo "== any vmlinux/System.map anywhere =="
find /userdisk -maxdepth 4 \( -name 'System.map*' -o -name 'vmlinux' \) 2>/dev/null | head -10
} > $OUT 2>&1
sync
cat $OUT
