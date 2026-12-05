#!/bin/sh
C=/userdisk/kbuild/linux-5.10.160/.config
echo "== NR_CPUS IN CONFIG =="
grep -n 'NR_CPUS' "$C" || echo "no NR_CPUS entry (default used)"
echo "== HZ =="
grep -n 'CONFIG_HZ' "$C" || echo "no HZ entry"
echo "== CPUINFO COUNT =="
grep -c '^processor' /proc/cpuinfo
echo "== POSSIBLE =="
cat /sys/devices/system/cpu/possible /sys/devices/system/cpu/present
echo "== DONE =="
