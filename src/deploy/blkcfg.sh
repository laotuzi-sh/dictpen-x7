#!/bin/sh
echo "== VENDOR SYMBOLS =="
for s in blk_integrity_register blk_wbt_init_disk blk_throtl_init blkcg_init_queue blkdev_report_zones blk_add_trace_rq bfq_init_queue blk_mq_poll_stats; do
  n=$(grep -c " $s$" /proc/kallsyms)
  echo "$s=$n"
done
echo "== OUR CONFIG =="
C=/userdisk/kbuild/linux-5.10.160/.config
for o in CONFIG_BLK_DEV_INTEGRITY CONFIG_BLK_WBT CONFIG_BLK_WBT_MQ CONFIG_BLK_DEV_THROTTLING CONFIG_BLK_CGROUP CONFIG_BLK_DEV_ZONED CONFIG_BLK_DEV_IO_TRACE CONFIG_IOSCHED_BFQ CONFIG_FAIL_MAKE_REQUEST CONFIG_BLK_DEBUG_FS CONFIG_SCSI_MQ_DEFAULT CONFIG_BLK_DEV_BSG CONFIG_BLK_INLINE_ENCRYPTION; do
  v=$(grep -E "^$o=|^# $o is not set" "$C" | head -1)
  echo "${v:-$o:ABSENT}"
done
echo "== VENDOR device_add_disk ADDR =="
grep -E ' (__device_add_disk|device_add_disk|add_disk)$' /proc/kallsyms
echo "== DONE =="
