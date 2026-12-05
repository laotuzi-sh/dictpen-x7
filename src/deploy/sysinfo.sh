#!/bin/sh
echo "=== POWER ==="
for b in /sys/class/power_supply/*; do
  [ -d "$b" ] || continue
  echo "-- $b"
  cat "$b/type" "$b/capacity" "$b/status" "$b/voltage_now" 2>/dev/null
done
echo "=== CPUFREQ ==="
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  echo "-- $p"
  cat "$p/scaling_governor" "$p/scaling_cur_freq" 2>/dev/null
done
echo "=== WATCHDOG ==="
ls /dev/watchdog* 2>/dev/null || echo no-watchdog-dev
cat /proc/sys/kernel/watchdog 2>/dev/null
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== MODH ==="
grep -c scmversion /userdisk/kbuild/linux-5.10.160/include/linux/module.h 2>/dev/null
echo "=== BOOT_SCRIPTS ==="
ls -l /userdisk/skip_re/ 2>/dev/null | head
echo "=== END ==="
