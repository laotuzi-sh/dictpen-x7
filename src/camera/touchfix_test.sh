#!/bin/sh
echo "=== display/backlight ==="
echo "max=$(cat /sys/class/backlight/backlight/max_brightness) cur=$(cat /sys/class/backlight/backlight/brightness)"
cat /sys/class/drm/card0-DSI-1/status 2>/dev/null
cat /sys/class/drm/card0-DSI-1/enabled 2>/dev/null
echo "=== hyn dmesg ==="
dmesg | grep -i hyn | tail -12
echo "=== irq before ==="
grep -i hyn /proc/interrupts
echo "=== rebind hyn_ts ==="
echo 1-001a > /sys/bus/i2c/drivers/hyn_ts/unbind
sleep 1
echo 1-001a > /sys/bus/i2c/drivers/hyn_ts/bind
sleep 1
echo "=== hyn dmesg after rebind ==="
dmesg | grep -i hyn | tail -12
echo "=== restart ui ==="
sh /userdisk/cam/ui_restart.sh
echo "=== irq after ==="
grep -i hyn /proc/interrupts
echo "=== event4 bytes in 3s (请触摸屏幕) ==="
timeout 3 cat /dev/input/event4 | wc -c
echo "=== irq final ==="
grep -i hyn /proc/interrupts
