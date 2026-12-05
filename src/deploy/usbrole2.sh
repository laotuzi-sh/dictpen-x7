#!/bin/sh
echo "== DT MOUNT =="
ls /proc/device-tree 2>/dev/null | head -5
echo "== DT USB NODES =="
for d in /proc/device-tree/usb* /proc/device-tree/*/usb@*; do
  [ -d "$d" ] || continue
  echo "--- $d"
  ls "$d" | tr '\n' ' '; echo
  [ -f "$d/dr_mode" ] && echo "dr_mode=$(tr -d '\000' < $d/dr_mode)"
done
echo "== EXTCON =="
for e in /sys/class/extcon/extcon*; do
  echo "--- $e name=$(cat $e/name 2>/dev/null)"
  for c in "$e"/cable.*; do [ -e "$c" ] && echo "  $(basename $c)=$(cat $c 2>/dev/null)"; done
done
echo "== HUS320 SYSFS =="
find /sys -iname '*husb320*' -maxdepth 6 2>/dev/null | head -20
echo "== DWC3 MODE FILES =="
find /sys -iname '*dwc3*' -maxdepth 6 2>/dev/null | head -20
echo "== DONE =="
