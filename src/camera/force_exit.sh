#!/bin/sh
killall camera 2>/dev/null
sleep 3
echo "== after kill =="
ps | awk '/camera|miniapp/ && !/awk/ {print}'
echo "== log =="
tail -5 /userdisk/cam/last_run.log
tail -4 /userdisk/cam/entry.log
