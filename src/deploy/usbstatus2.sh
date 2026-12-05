#!/bin/sh
# USB 状态与崩溃信息汇总（只读 + 启动 watcher）
LOG=/userdisk/diag/usbmount.log
mkdir -p /userdisk/diag
echo "== UPTIME =="
uptime
echo "== REBOOT REASON =="
cat /proc/sys/kernel/panic_on_oops 2>/dev/null
echo "== MODULES =="
awk '{printf "%s ",$1}' /proc/modules; echo
echo "== FILESYSTEMS =="
grep -E 'vfat|exfat' /proc/filesystems
echo "== USB DEVICES =="
ls /sys/bus/usb/devices 2>/dev/null
echo "== SCSI HOST =="
ls -d /sys/class/scsi_host/* 2>/dev/null
echo "== BLOCK =="
grep -E ' sd| mmcblk' /proc/partitions
echo "== WATCHER =="
if pgrep -f usbmount.sh >/dev/null 2>&1; then
  echo "watcher running: $(pgrep -f usbmount.sh | tr '\n' ' ')"
else
  echo "watcher not running -> starting"
  setsid sh /userdisk/kbuild/usbmount.sh </dev/null >/dev/null 2>&1 &
  sleep 1
  pgrep -f usbmount.sh | tr '\n' ' '; echo
fi
echo "== LOG TAIL =="
tail -5 "$LOG" 2>/dev/null
echo "== PSTORE =="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "== LAST CRASH (head) =="
for f in /sys/fs/pstore/dmesg-ramoops-*; do
  [ -f "$f" ] || continue
  echo "--- $f"
  head -40 "$f" 2>/dev/null | grep -E 'Unable to handle|BUG:|Call trace|pc :|lr :|Comm:|Internal error|panic' | head -12
done
echo "== DONE =="
