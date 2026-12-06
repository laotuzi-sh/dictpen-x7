#!/bin/sh
# 方向修复(0x0101=0x03)后的 720p/2592 回归包装：
# 暂停 CaptureFrame 守护 -> 跑 test720fix.sh -> 恢复守护
LOG=/userdisk/diag/regress.log
mkdir -p /userdisk/diag
exec >"$LOG" 2>&1
echo "=== regress start $(date)"
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
echo "cf_guards=$CF_GUARDS cf_pid=$(pidof CaptureFrame)"
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
sleep 1
/bin/sh /userdisk/vidrec/test720fix.sh
echo "test720fix rc=$?"
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
sleep 2
echo "--- restore state"
ps w | grep -E "CaptureFrame|rkaiq" | grep -v grep
echo "=== regress done $(date)"
