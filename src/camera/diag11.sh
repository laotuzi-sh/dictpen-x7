#!/bin/sh
echo "== ui procs =="
ps -ef | grep -iE "dictpen|qt|weston|imgviewer|miniapp|gui|main" | grep -v grep
echo "== drm users =="
for p in /proc/[0-9]*; do
  pid=${p#/proc/}
  ls -l $p/fd 2>/dev/null | grep -q "card0" && echo "pid $pid: $(cat $p/comm 2>/dev/null)"
done
echo "== touch users =="
for p in /proc/[0-9]*; do
  pid=${p#/proc/}
  ls -l $p/fd 2>/dev/null | grep -q "event4" && echo "pid $pid: $(cat $p/comm 2>/dev/null)"
done
echo "== touch abs =="
hexdump -C /dev/input/event4 2>/dev/null | head -0
