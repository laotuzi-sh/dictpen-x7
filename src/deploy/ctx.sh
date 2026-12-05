#!/bin/sh
KD=/userdisk/kbuild/linux-5.10.160
OUT=/userdisk/diag/ctx.txt
{
echo "== sd_mod Makefile =="
cat $KD/drivers/scsi/Makefile | grep -E "sd_mod|sd_zbc"
echo "== sd.c head =="
sed -n '1,60p' $KD/drivers/scsi/sd.c | nl -ba
echo "== sd.h 120-140 =="
sed -n '118,140p' $KD/drivers/scsi/sd.h | nl -ba -v118
echo "== sd_zbc 145-160/680-730/760-770 =="
sed -n '145,160p' $KD/drivers/scsi/sd_zbc.c | nl -ba -v145
sed -n '680,730p' $KD/drivers/scsi/sd_zbc.c | nl -ba -v680
sed -n '755,770p' $KD/drivers/scsi/sd_zbc.c | nl -ba -v755
echo "== fat file.c 130-150 =="
sed -n '130,150p' $KD/fs/fat/file.c | nl -ba -v130
echo "== scsi_sysfs 1630-1650 =="
sed -n '1630,1650p' $KD/drivers/scsi/scsi_sysfs.c | nl -ba -v1630
echo "== hosts 478-495 =="
sed -n '478,495p' $KD/drivers/scsi/hosts.c | nl -ba -v478
} > $OUT 2>&1
sync
cat $OUT
