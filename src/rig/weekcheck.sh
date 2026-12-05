#!/bin/sh
echo "=== DISK ==="
df -h /userdisk /userdata 2>&1
echo "=== POWER STATE ==="
cat /sys/power/state 2>/dev/null
for f in capacity status current_now voltage_now; do printf "%s=%s\n" "$f" "$(cat /sys/class/power_supply/battery/$f 2>/dev/null)"; done
echo "=== AUTO POWEROFF CONFIG ==="
grep -rilE "poweroff|auto_sleep|sleep_time|standby|shutdown" /userdata/cfg /etc/init.d 2>/dev/null | head -10
echo "=== POWER PROCS ==="
ps | grep -iE "power|sleep|standby|guardian" | grep -v grep | head -12
echo "=== CFG LIST ==="
ls /userdata/cfg 2>/dev/null | head -30
echo "=== LOG SIZE ==="
ls -l /userdisk/diag/ 2>/dev/null
echo "=== DONE ==="
