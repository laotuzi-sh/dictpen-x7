#!/bin/sh
LOG=/userdisk/cam/stress10.log
for i in 1 2 3 4 5 6 7 8 9 10; do
    UP=$(cut -d. -f1 /proc/uptime)
    echo "=== shot $i $(date '+%F %T') uptime=$UP" >> "$LOG"
    sh /userdisk/cam/camera.sh --shot >> "$LOG" 2>&1
    sleep 10
done
echo "DONE $(date '+%F %T') uptime=$(cut -d. -f1 /proc/uptime)" >> "$LOG"
