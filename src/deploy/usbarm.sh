#!/bin/sh
mkdir -p /userdisk/diag /userdisk/usb
echo "== WATCHER =="
pgrep -af usbmount.sh
echo "== MOUNT DIR =="
ls -ld /userdisk/usb
echo "== LOG =="
ls -l /userdisk/diag/usbmount.log 2>/dev/null
cat /userdisk/diag/usbmount.log 2>/dev/null | tail -5
echo "== DMESG CAPTURE =="
if pgrep -f 'dmesg -w' >/dev/null 2>&1; then
  echo "capture already running"
else
  setsid sh -c 'dmesg -w > /userdisk/diag/usb_dmesg.log 2>&1' </dev/null >/dev/null 2>&1 &
  sleep 1
  pgrep -af 'dmesg -w'
fi
echo "== READY =="
