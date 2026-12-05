#!/bin/sh
OUT=/userdisk/diag/trace_extract.txt
mkdir -p /userdisk/diag
{
echo "== call trace segment (ramoops-0 lines 1830-1905) =="
sed -n '1830,1905p' /sys/fs/pstore/dmesg-ramoops-0
echo "== sd.c elevator refs =="
grep -n 'elevator' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c
echo "== sd_probe source 1 =="
grep -n 'static int sd_probe' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c
echo "== scsi_mq_alloc_queue =="
grep -n 'scsi_mq_alloc_queue\|blk_mq_init_queue\|elevator_init_mq' /userdisk/kbuild/linux-5.10.160/drivers/scsi/scsi_lib.c | head -20
echo "== block elevator_init_mq =="
grep -rn 'elevator_init_mq' /userdisk/kbuild/linux-5.10.160/block/*.c | head -20
} > $OUT 2>&1
sync
echo DONE
