#!/bin/sh
echo "== UPTIME =="
uptime
echo "== SCSI HOST =="
ls -d /sys/class/scsi_host/* 2>/dev/null || echo no-host
echo "== SCSI DEV =="
ls -d /sys/class/scsi_device/* 2>/dev/null || echo no-scsi-dev
echo "== SD =="
ls /dev/sd* 2>/dev/null || echo no-sd
echo "== USB =="
ls /sys/bus/usb/devices 2>/dev/null
echo "== DMESG LOG TAIL =="
tail -30 /userdisk/diag/usb_dmesg.log 2>/dev/null
echo "== DONE =="
