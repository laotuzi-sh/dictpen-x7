#!/bin/sh
D=/userdisk/kbuild/linux-5.10.160/drivers/scsi
echo "== scsi_alloc_sdev 1620-1660 =="
sed -n '1620,1660p' $D/scsi_sysfs.c
echo "== sd_probe 3410,3500 =="
sed -n '3410,3500p' $D/sd.c
echo "== END =="
