#!/bin/sh
echo "=== CAM FILES ==="
ls /userdisk/cam/ | grep -v bak
echo "=== STRINGS ==="
for f in /userdisk/cam/camera /userdisk/cam/camwatch /userdisk/cam/camserve; do
  printf "%s: " "$f"
  strings "$f" 2>/dev/null | grep -c mpi_enc_test
done
echo "=== INIT SCRIPTS ==="
grep -rn mpi_enc_test /etc/init.d /etc/rc.d /oem 2>/dev/null | head
echo "=== RUNNING ==="
ps -ef | grep -v grep | grep -E 'camera|camwatch|camserve|mpi' | head
echo "=== UPTIME ==="
cat /proc/uptime
