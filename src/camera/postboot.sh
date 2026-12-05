#!/bin/sh
echo "== procs =="
ps | awk '/miniapp|camwatch|camserve|guardian_run \/usr\/bin\/runDictPen/ && !/awk/ {print}'
echo "== cam logs =="
tail -2 /userdisk/cam/camwatch.log
tail -2 /userdisk/cam/camserve.log
echo "== input =="
ls -l /dev/input/event0 /dev/input/event2 /dev/input/event4 2>/dev/null
echo "== boot log =="
tail -3 /userdisk/diag/boot.log 2>/dev/null
