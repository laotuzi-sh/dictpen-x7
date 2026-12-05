#!/bin/sh
OUT=/userdisk/diag/after_reboot.txt
{
echo "== date/uptime =="
date
uptime
echo "== pstore =="
ls -l /sys/fs/pstore/ 2>/dev/null
for f in /sys/fs/pstore/dmesg-ramoops-*; do
  [ -f "$f" ] || continue
  echo "-- $f --"
  head -3 "$f"
  grep -nE 'Unable to handle|Internal error|Kernel panic|Call trace|sd_probe|elv_support|Out of memory|oom-kill|watchdog|watchdog: BUG' "$f" | tail -20
done
echo "== current dmesg version =="
dmesg | grep -m1 'Linux version'
echo "== uptime boot marker =="
dmesg | head -3
echo "== BTF =="
ls -l /sys/kernel/btf/vmlinux 2>&1
echo "== /userdisk/kernel =="
ls -la /userdisk/kernel 2>/dev/null | head -30
echo "== /userdisk top =="
ls -la /userdisk | head -30
echo "== guard =="
grep -c USB_GUARD /userdisk/skip_re/sysboot.sh 2>/dev/null
lsmod | head -5
} > $OUT 2>&1
sync
cat $OUT
