#!/bin/sh
echo "=== WHO MAPS LVGL ==="
for p in /proc/[0-9]*/maps; do
  if grep -q liblvgl "$p" 2>/dev/null; then
    pid=$(echo "$p" | cut -d/ -f3)
    echo "pid=$pid cmd=$(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null)"
  fi
done | sort -u | head -10
echo "=== TOP BINARIES ==="
ls -S /usr/bin | head -12
echo "=== UI STRINGS ==="
for b in $(ls -S /usr/bin | head -8); do
  echo "-- $b --"
  strings /usr/bin/$b 2>/dev/null | grep -iE "album|gallery|photo|picture|thumbnail|file_manager" | head -6
done
echo "=== RUNNING APPS ==="
ps | grep -vE "\[|grep" | tail -25
echo "=== DONE ==="
