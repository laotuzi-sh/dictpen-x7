#!/bin/sh
for f in /sys/fs/pstore/dmesg-ramoops-0 /sys/fs/pstore/dmesg-ramoops-1; do
  echo "===== $f ====="
  ls -l "$f" 2>/dev/null
  grep -iE "panic|oops|Unable to handle|Call trace|watchdog|thermal|reboot|Internal error|BUG" "$f" 2>/dev/null | tail -12
  echo "--- tail ---"
  tail -c 1200 "$f" 2>/dev/null
  echo
done
