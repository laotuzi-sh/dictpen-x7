#!/bin/sh
# 按进程名匹配, 避免 PID 复用误杀 (原先硬编码 kill 2955 / 2944)
pkill -f "/usr/bin/guardian_run /usr/bin/runDictPen" 2>/dev/null
pkill -f "/usr/bin/guardian_run /usr/bin/runCapFrame" 2>/dev/null
echo "== runDictPen =="
cat /usr/bin/runDictPen
echo "== guardian strings =="
strings /usr/bin/guardian_run | grep -iE "usage|restart|respawn|kill|sig|interval|delay" | head -20
echo "== init scripts =="
ls /etc/init.d/ | head -40
