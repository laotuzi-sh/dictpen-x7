#!/bin/sh
echo "== ps =="
ps | awk '/camera|miniapp/ && !/awk/ {print}'
echo "== cam log tail =="
tail -20 /userdisk/cam/last_run.log 2>/dev/null
echo "== entry log =="
tail -5 /userdisk/cam/entry.log 2>/dev/null
