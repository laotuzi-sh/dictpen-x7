#!/bin/sh
OUT=/userdisk/diag/sd_probe_src.txt
{
echo "== sd_probe 3386-3545 =="
sed -n '3386,3545p' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c
echo "== genhd 760-810 =="
sed -n '760,810p' /userdisk/kbuild/linux-5.10.160/block/genhd.c
echo "== md5 modules =="
md5sum /userdisk/usbmods/sd_mod.ko /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd_mod.ko
echo "== sd.c mtime =="
ls -l --time-style=+%H:%M:%S /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c
} > $OUT 2>&1
sync
echo DONE
