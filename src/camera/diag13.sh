#!/bin/sh
echo "== S22-app-launcher =="
cat /etc/init.d/S22-app-launcher 2>/dev/null
echo "== S50launcher =="
cat /etc/init.d/S50launcher 2>/dev/null
echo "== S99input-event-daemon =="
cat /etc/init.d/S99input-event-daemon 2>/dev/null
echo "== guardian ps =="
ps -ef | grep guardian | grep -v grep
