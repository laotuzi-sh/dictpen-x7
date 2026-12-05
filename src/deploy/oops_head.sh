#!/bin/sh
F=/sys/fs/pstore/dmesg-ramoops-0
echo "== OOPS HEADER =="
grep -aE 'Unable to handle|Internal error|BUG:|Oops|kernel NULL|pc :|lr :|sp :|x29:|Call trace|Workqueue|Comm:|Modules linked in|CPU:|task:' "$F" | head -40
echo "== CALL TRACE BLOCK =="
awk '/Call trace:/{f=1} f{print; c++} c>40{exit}' "$F"
echo "== DONE =="
