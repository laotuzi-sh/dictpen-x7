#!/bin/sh
echo "=== SLEEP PROCS ==="
for p in $(pgrep -f "sleep 480"); do
  echo "pid=$p ppid=$(sed -n 's/^PPid:[[:space:]]*//p' /proc/$p/status)"
  PP=$(sed -n 's/^PPid:[[:space:]]*//p' /proc/$p/status)
  echo "parent_cmd:"; tr '\0' ' ' < /proc/$PP/cmdline 2>/dev/null; echo
done
echo "=== GREP POWEROFF ==="
grep -rnE "poweroff|sleep 480|auto_power" /usr/bin/runSysconfigMgr /usr/bin/runCapFrame /userdata/cfg/sys_config.conf 2>/dev/null | head -12
echo "=== SYS_CONFIG POWER KEYS ==="
grep -iE "sleep|power|standby|idle|off" /userdata/cfg/sys_config.conf 2>/dev/null | head -15
echo "=== DONE ==="
