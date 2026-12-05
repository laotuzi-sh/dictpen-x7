#!/bin/sh
strings /usr/bin/sysconfig-manager 2>/dev/null | grep -i "poweroff" | head -20
echo "=== IDLE ==="
strings /usr/bin/sysconfig-manager 2>/dev/null | grep -i "idle" | head -20
echo "=== RUN SCRIPT ==="
cat /usr/bin/runSysconfigMgr 2>/dev/null | head -20
