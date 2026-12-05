#!/bin/sh
OUT=/userdisk/diag/find_ko.txt
{
echo "== search all sd_mod/usb-storage ko on device =="
find / -name 'sd_mod.ko*' 2>/dev/null
find / -name 'usb-storage.ko*' 2>/dev/null
find / -name 'scsi_mod.ko*' 2>/dev/null
echo "== modules dirs =="
ls /lib/modules/ 2>/dev/null
ls /vendor/lib/modules 2>/dev/null
ls /usr/lib/modules 2>/dev/null
echo "== config.gz =="
ls -l /proc/config.gz 2>&1
zcat /proc/config.gz 2>/dev/null | grep -E 'CONFIG_FAIL_MAKE_REQUEST|CONFIG_BLK_DEV_ZONED|CONFIG_BLK_DEV_INTEGRITY|CONFIG_BLK_DEV_THROTTLING|CONFIG_SMP|CONFIG_DEBUG_BLOCK_EXT_DEVT|CONFIG_SCSI_UFS|CONFIG_BLK_WBT|CONFIG_BLK_CGROUP'
echo "== tree .config same keys =="
grep -E '^CONFIG_(FAIL_MAKE_REQUEST|BLK_DEV_ZONED|BLK_DEV_INTEGRITY|BLK_DEV_THROTTLING|SMP|DEBUG_BLOCK_EXT_DEVT|SCSI_UFS|BLK_WBT|BLK_CGROUP)' /userdisk/kbuild/linux-5.10.160/.config
echo "== config.gz vs tree diff summary =="
zcat /proc/config.gz > /tmp/run_config.txt 2>/dev/null
diff /tmp/run_config.txt /userdisk/kbuild/linux-5.10.160/.config > /userdisk/diag/config_diff.txt 2>&1
wc -l /userdisk/diag/config_diff.txt
head -60 /userdisk/diag/config_diff.txt
} > $OUT 2>&1
sync
cat $OUT
