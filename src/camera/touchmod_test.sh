#!/bin/sh
echo "=== ko path ==="
find /lib/modules /vendor /oem -name 'hynitron_touch.ko' 2>/dev/null | head -5
echo "=== rmmod ==="
rmmod hynitron_touch
echo "rmmod rc=$?"
sleep 1
echo "=== modprobe ==="
modprobe hynitron_touch
echo "modprobe rc=$?"
sleep 1
echo "=== dmesg ==="
dmesg | grep -i hyn | tail -15
echo "=== irq ==="
grep -i hyn /proc/interrupts
echo "=== event4 ==="
ls -l /dev/input/event4
echo "=== event4 bytes in 3s (请触摸屏幕) ==="
timeout 3 cat /dev/input/event4 | wc -c
echo "=== irq after ==="
grep -i hyn /proc/interrupts
