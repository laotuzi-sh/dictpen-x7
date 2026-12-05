#!/bin/sh
KD=/userdisk/kbuild/linux-5.10.160
OUT=/userdisk/diag/sd_inspect.txt
{
echo "== devt =="
cat /sys/block/mmcblk0/dev 2>/dev/null
cat /sys/block/mmcblk0/size 2>/dev/null
echo "== get_gendisk export =="
grep -n "EXPORT_SYMBOL.*get_gendisk" $KD/block/genhd.c
grep -n "get_gendisk" $KD/Module.symvers 2>/dev/null | head
grep -E " (get_gendisk|set_capacity_revalidate_and_notify)$" /proc/kallsyms
echo "== genhd.h struct gendisk =="
sed -n '/^struct gendisk {/,/^};/p' $KD/include/linux/genhd.h
echo "== hd_struct =="
sed -n '/^struct hd_struct {/,/^};/p' $KD/include/linux/genhd.h
echo "== sd.c gendisk field usages =="
grep -n -E "disk->(queue|fops|private_data|flags|events|event_flags|disk_name|major|first_minor|part0|part_tbl)|get_capacity\(|bdev->bd_disk|set_capacity" $KD/drivers/scsi/sd.c
echo "== sd.c line ranges =="
for r in "140,160" "670,690" "815,830" "995,1010" "1235,1250" "1395,1415" "2945,2965" "2995,3015" "3185,3205" "3275,3295" "3415,3440" "3445,3500" "3530,3545" "3565,3600"; do
  echo "---- $r ----"
  sed -n "${r}p" $KD/drivers/scsi/sd.c | nl -ba -v $(echo $r | cut -d, -f1)
done
echo "== block_device usages in sd.c/sd.h =="
grep -n -E "bd_disk|bd_inode|bd_part|bd_partno|bdev_nr_sectors" $KD/drivers/scsi/sd.c $KD/drivers/scsi/sd.h
echo "== disk_devt/defs =="
grep -n -E "disk_devt|define GD_|bdev_nr_sectors" $KD/include/linux/genhd.h $KD/include/linux/blkdev.h $KD/include/linux/part_stat.h 2>/dev/null | head -30
} > $OUT 2>&1
sync
echo DONE
