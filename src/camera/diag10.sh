#!/bin/sh
echo "== user processes =="
ps -ef 2>/dev/null | grep -v "\[" | tail -40
echo "== drm cards =="
for c in /sys/class/drm/card0 /sys/class/drm/card1; do echo "-- $c"; cat $c/device/uevent 2>/dev/null; done
echo "== connectors =="
for c in /sys/class/drm/card*-*; do
  st=$(cat $c/status 2>/dev/null)
  md=$(head -1 $c/modes 2>/dev/null)
  echo "$(basename $c): status=$st mode=$md"
done
echo "== touch details =="
grep -A6 'hyn_ts' /proc/bus/input/devices
