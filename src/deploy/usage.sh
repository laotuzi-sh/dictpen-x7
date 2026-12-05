#!/bin/sh
KD=/userdisk/kbuild/linux-5.10.160
OUT=/userdisk/diag/usage.txt
{
echo "== ->limits. in built modules =="
grep -rn -- "->limits\." $KD/drivers/scsi $KD/drivers/usb/storage $KD/fs/fat $KD/fs/exfat $KD/fs/nls $KD/lib/sg_pool.c 2>/dev/null | grep -v "\.mod\.c\|\.o:" 
echo "== .class assignment =="
grep -rn -- "\.class = &" $KD/drivers/scsi $KD/drivers/usb/storage 2>/dev/null | grep -v "\.o:"
echo "== gendisk fields in scsi =="
grep -rn -- "disk->queue\|disk->private_data\|disk->fops\|disk->flags\|disk->state\|->bd_disk" $KD/drivers/scsi 2>/dev/null | grep -v "\.o:" | grep -v "^.*sd.c"
echo "== rq_disk =="
grep -rn -- "rq_disk" $KD/drivers/scsi 2>/dev/null | grep -v "\.o:"
echo "== struct request def location =="
grep -rn "^struct request {" $KD/include/linux/ | head
echo "== queue gated members =="
awk '/^struct request_queue \{/,/^\};/' $KD/include/linux/blkdev.h | grep -n -E "^#|limits|integrity|zoned|cgroup|wbt|blk_trace|debugfs|tag_set|sched|mq_ops" | head -60
echo "== struct device size refs =="
grep -n "GENERIC_MSI_IRQ\|CONFIG_PINCTRL\|CONFIG_DMA_OPS\|CONFIG_NUMA" $KD/include/config/auto.conf
} > $OUT 2>&1
sync
echo DONE
