#!/bin/sh
echo "===== MOUNTS ====="
mount | grep -E "iqfiles|userdisk" 
echo "===== IQFILES ====="
ls -l /etc/iqfiles 2>/dev/null | head -40
echo "===== PS ====="
ps | head -60
echo "===== CAMERA BINS ====="
for d in /userdisk /userdisk/cam /userdisk/camera /userdisk/secondary /userdisk/secondary/miniapp; do
  echo "--- $d ---"
  ls -l "$d" 2>/dev/null | head -30
done
echo "===== CAM SH ====="
cat /userdisk/cam/cam.sh 2>/dev/null
echo "===== JSON SAMPLE ====="
cat /userdisk/photos/IMG_20261204_132610_034.json 2>/dev/null
echo
echo "===== IQ MTIME ====="
find /etc/iqfiles -newer /etc/iqfiles -type f 2>/dev/null | head
ls -l --time-style=full-iso /etc/iqfiles/*.xml 2>/dev/null | head -20
echo "===== DONE ====="
