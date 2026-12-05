#!/bin/sh
echo "===== runDictPen full ====="
cat /usr/bin/runDictPen
echo
echo "===== /userdisk/camera/cam.sh ====="
cat /userdisk/camera/cam.sh
echo
echo "===== /userdisk/camera/touch.pl (head) ====="
head -60 /userdisk/camera/touch.pl
echo
echo "===== ps ====="
ps
echo
echo "===== keys ====="
ls /dev/input/
cat /proc/bus/input/devices 2>/dev/null | grep -E "Name|Handlers"
