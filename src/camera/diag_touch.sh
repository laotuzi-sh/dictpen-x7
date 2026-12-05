#!/bin/sh
echo "== camera log full =="
cat /userdisk/cam/last_run.log
echo "== fd holders event4 =="
for p in /proc/[0-9]*; do
  pid=${p#/proc/}
  for f in $p/fd/*; do
    tgt=$(readlink $f 2>/dev/null)
    if [ "$tgt" = "/dev/input/event4" ]; then
      echo "pid=$pid comm=$(cat $p/comm 2>/dev/null)"
    fi
  done
done
echo "== cpu =="
cat /proc/loadavg
