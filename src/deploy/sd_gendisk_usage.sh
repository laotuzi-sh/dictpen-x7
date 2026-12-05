#!/bin/sh
OUT=/userdisk/diag/sd_gendisk_usage.txt
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
{
echo "== sd.c gendisk field usage =="
grep -nE 'gd->|disk->|sdkp->disk->|set_capacity|get_capacity|disk_devt|part0|scsi_disk\(' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.c | head -80
echo "== sd.h scsi_disk macro =="
grep -n -A6 'scsi_disk(struct gendisk' /userdisk/kbuild/linux-5.10.160/drivers/scsi/sd.h
echo "== event fn symbols =="
grep -E ' (disk_alloc_events|disk_add_events|disk_block_events|disk_check_events|disk_clear_events)$' /proc/kallsyms
} > $OUT 2>&1
sync
cat $OUT
