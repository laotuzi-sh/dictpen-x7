#!/bin/sh
echo "=== date/uptime ==="
date
uptime
echo "=== procs ==="
echo "miniapp=[$(pidof miniapp)] capture=[$(pidof CaptureFrame)] camera=[$(pidof camera)]"
echo "runDictPen guards: [$(pgrep -f /usr/bin/runDictPen)]"
echo "runCapFrame guards: [$(pgrep -f /usr/bin/runCapFrame)]"
echo "=== hyn_ts sysfs ==="
ls -l /sys/bus/i2c/devices/1-001a/ 2>/dev/null
echo "driver:"
ls -l /sys/bus/i2c/devices/1-001a/driver 2>/dev/null
echo "=== interrupts ==="
grep -i -E 'hyn|touch|1-001a' /proc/interrupts
echo "=== dmesg tail ==="
dmesg | tail -25
echo "=== backlight ==="
cat /sys/class/backlight/backlight/brightness
echo "=== event4 bytes in 3s (请触摸屏幕) ==="
timeout 3 cat /dev/input/event4 | wc -c
echo "=== irq snapshot ==="
grep -i -E 'hyn|touch|1-001a' /proc/interrupts
sleep 2
grep -i -E 'hyn|touch|1-001a' /proc/interrupts
