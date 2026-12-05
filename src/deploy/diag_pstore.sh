#!/bin/sh
LOG=/userdisk/diag/pstore_analysis.txt
mkdir -p /userdisk/diag
{
echo "== pstore files =="
ls -l /sys/fs/pstore/
echo "== ramoops-0 panic/oops markers =="
grep -nE 'Kernel panic|Internal error|Unable to handle|Call trace|CPU: [0-9]|pc :|lr :|sp :|sd_probe|usb_stor|queue_delayed|add_timer|do_raw_spin|Oops|BUG:' /sys/fs/pstore/dmesg-ramoops-0 | tail -60
echo "== ramoops-0 tail 80 =="
tail -80 /sys/fs/pstore/dmesg-ramoops-0
echo "== guard search =="
grep -rn USB_GUARD /userdisk/kbuild/ 2>/dev/null | head -20
echo "== sysboot location =="
ls -l /userdisk/kbuild/sysboot.sh /userdisk/sysboot.sh 2>/dev/null
grep -n 'usb' /userdisk/kbuild/sysboot.sh 2>/dev/null | head -20
echo "== sd.c patch check =="
grep -n 'sdev_dev' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c | head -10
grep -n 'sdkp->dev.parent' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c | head -10
} > $LOG 2>&1
sync
cat $LOG
