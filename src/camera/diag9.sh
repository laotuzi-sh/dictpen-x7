#!/bin/sh
echo "== fb =="
ls -l /dev/fb* 2>/dev/null
for f in /sys/class/graphics/fb0; do
  echo "name=$(cat $f/name 2>/dev/null) virt=$(cat $f/virtual_size 2>/dev/null) bpp=$(cat $f/bits_per_pixel 2>/dev/null) stride=$(cat $f/stride 2>/dev/null)"
done
echo "== dri =="
ls -l /dev/dri 2>/dev/null
echo "== input devices =="
cat /proc/bus/input/devices | grep -E "Name|Handlers|Phys" | head -40
echo "== ps =="
ps | head -30
echo "== fb console =="
cat /sys/class/graphics/fb0/blank 2>/dev/null
cat /sys/class/graphics/fbcon/rotate 2>/dev/null
