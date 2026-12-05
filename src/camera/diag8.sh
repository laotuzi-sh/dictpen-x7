#!/bin/sh
echo "== kallsyms vepu =="
grep -iE "vepu|jpege" /proc/kallsyms | head -20
echo "== kallsyms mpp =="
grep -iE "mpp_service|mpp_srv" /proc/kallsyms | head -10
echo "== config =="
ls -l /proc/config.gz 2>/dev/null
echo "== dt top nodes =="
ls /proc/device-tree | head -60
echo "== ff4 nodes =="
find /proc/device-tree -maxdepth 2 -name "*ff4*" -o -maxdepth 2 -name "*ff3*" 2>/dev/null | head
echo "== clock providers =="
grep -iE "vepu|enc" /proc/device-tree/clock-controller*/clock-names 2>/dev/null | head
