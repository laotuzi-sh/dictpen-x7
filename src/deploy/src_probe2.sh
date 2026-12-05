#!/bin/sh
D=/userdisk/kbuild/linux-5.10.160/drivers/usb/storage
echo "== SOURCE REFS =="
grep -n 'scan_dwork\|INIT_DELAYED_WORK\|queue_delayed_work\|struct us_data' $D/usb.c $D/usb.h | head -40
echo "== PROBE2 BODY =="
awk '/^int usb_stor_probe2/,/^}/' $D/usb.c | head -120
echo "== END =="
