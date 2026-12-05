#!/bin/sh
echo "== DR_MODE (DT) =="
for f in $(find /proc/device-tree -name dr_mode 2>/dev/null); do
  echo "$f : $(tr -d '\000' < "$f")"
done
echo "== USB ROLE =="
ls /sys/class/usb_role/ 2>/dev/null
for r in /sys/class/usb_role/*/role; do [ -f "$r" ] && echo "$r = $(cat $r)"; done
echo "== DWC3 =="
ls /sys/bus/platform/drivers/dwc3/ 2>/dev/null
echo "== XHCI =="
ls /sys/bus/platform/drivers/xhci-hcd/ 2>/dev/null
echo "== UDC =="
cat /sys/class/udc/*/state 2>/dev/null
echo "== GADGET UDC =="
cat /sys/kernel/config/usb_gadget/rockchip/UDC 2>/dev/null
echo "== EXTcon =="
ls /sys/class/extcon/ 2>/dev/null
echo "== TCPC =="
ls /sys/class/typec/ 2>/dev/null
for p in /sys/class/typec/port*/; do
  echo "-- $p"
  cat "$p/power_role" "$p/data_role" 2>/dev/null
done
echo "== DMESG USB =="
dmesg | grep -iE 'dwc3|xhci|otg|role|usb-storage|scsi host' | tail -25
echo "== DONE =="
