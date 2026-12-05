#!/bin/sh
echo "== KERNEL =="
uname -a
echo "== PANIC SETTINGS =="
cat /proc/sys/kernel/panic /proc/sys/kernel/panic_on_oops
echo "== CONFIG (USB/SCSI) =="
if [ -f /proc/config.gz ]; then
  zcat /proc/config.gz | grep -E 'CONFIG_USB_STORAGE|CONFIG_USB_UAS|CONFIG_SCSI=|CONFIG_BLK_DEV_SD|CONFIG_SCSI_MOD|CONFIG_USB_DWC3|CONFIG_USB_XHCI'
else
  echo no-config-gz
fi
echo "== VENDOR KO SEARCH =="
for d in /lib/modules /vendor/lib/modules /odm/lib/modules /oem/lib/modules /usr/lib/modules /system/lib/modules; do
  [ -d "$d" ] && { echo "-- $d"; find "$d" -name '*.ko' 2>/dev/null | head -50; }
done
echo "== ALL KO (rootfs, max 200) =="
find / -xdev -name '*.ko' 2>/dev/null | grep -v '^/userdisk/' | head -200
echo "== OUR MODS =="
ls -l /userdisk/usbmods/
echo "== DMESG -w SUPPORT =="
dmesg -w >/dev/null 2>&1 &
P=$!
sleep 1
kill $P 2>/dev/null
echo "dmesg-w-background-tested pid=$P"
echo "== DONE =="
