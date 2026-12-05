#!/bin/sh
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
OUT=/userdisk/diag/bdev_off.txt
{
echo "== symbols =="
grep -E " (bdev_disk_changed|bdev_release|blkdev_get_by_dev|blkdev_get_no_open|bdev_get_gendisk|disk_alloc_events|disk_add_events|register_kprobe|unregister_kprobe|blkdev_put)$" /proc/kallsyms
echo "== get_gendisk source =="
sed -n '/^struct gendisk \*get_gendisk/,/^}/p' /userdisk/kbuild/linux-5.10.160/block/genhd.c
grep -n "EXPORT_SYMBOL" /userdisk/kbuild/linux-5.10.160/block/genhd.c | grep -i gendisk
echo "== block_device =="
sed -n '/^struct block_device {/,/^};/p' /userdisk/kbuild/linux-5.10.160/include/linux/fs.h
} > $OUT 2>&1
ADDR=$(grep -E " bdev_disk_changed$" /proc/kallsyms | cut -d' ' -f1)
if [ -n "$ADDR" ]; then
  A=$((0x$ADDR)); S=$(printf '0x%x' $((A))); E=$(printf '0x%x' $((A+0x260)))
  chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=$S --stop-address=$E $IMG >> $OUT 2>&1
fi
ADDR2=$(grep -E " bdev_release$" /proc/kallsyms | cut -d' ' -f1)
if [ -n "$ADDR2" ]; then
  A=$((0x$ADDR2)); S=$(printf '0x%x' $((A))); E=$(printf '0x%x' $((A+0x200)))
  echo "== bdev_release ==" >> $OUT
  chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=$S --stop-address=$E $IMG >> $OUT 2>&1
fi
sync
echo DONE
