#!/bin/sh
OUT=/userdisk/diag/gc05_tree.txt
T=/userdisk/gc05a2build/kernel-develop-5.10
{
echo "== tree info =="
ls -ld $T
head -8 $T/Makefile 2>/dev/null
ls -l $T/.config $T/include/generated/autoconf.h $T/include/config/auto.conf 2>/dev/null
echo "== NR_CPUS in gc05 =="
grep -n 'CONFIG_NR_CPUS' $T/.config $T/include/config/auto.conf 2>/dev/null
grep -n 'CONFIG_NR_CPUS' $T/include/generated/autoconf.h 2>/dev/null
echo "== gendisk/device related configs gc05 =="
grep -E '^CONFIG_(FAIL_MAKE_REQUEST|GENERIC_MSI_IRQ|GENERIC_MSI_IRQ_DOMAIN|PINCTRL|NUMA|BLK_DEV_ZONED|BLK_DEV_INTEGRITY|SMP|BLK_DEV_THROTTLING|BLK_WBT|BLK_CGROUP|SCSI|USB_STORAGE|SCSI_MOD|BLK_DEV_SD)=' $T/.config
echo "== same keys our tree =="
grep -E '^CONFIG_(FAIL_MAKE_REQUEST|GENERIC_MSI_IRQ|GENERIC_MSI_IRQ_DOMAIN|PINCTRL|NUMA|BLK_DEV_ZONED|BLK_DEV_INTEGRITY|SMP|BLK_DEV_THROTTLING|BLK_WBT|BLK_CGROUP|SCSI|USB_STORAGE|SCSI_MOD|BLK_DEV_SD)=' /userdisk/kbuild/linux-5.10.160/.config
echo "== diff line count gc05 vs kbuild =="
diff $T/.config /userdisk/kbuild/linux-5.10.160/.config > /userdisk/diag/gc05_vs_kbuild_diff.txt 2>&1
wc -l /userdisk/diag/gc05_vs_kbuild_diff.txt
echo "== diff first 80 =="
head -80 /userdisk/diag/gc05_vs_kbuild_diff.txt
echo "== existing ko in gc05 tree =="
ls -l $T/drivers/scsi/sd_mod.ko $T/drivers/scsi/scsi_mod.ko $T/drivers/usb/storage/usb-storage.ko 2>/dev/null
echo "== gc05 Image =="
ls -l $T/arch/arm64/boot/Image* 2>/dev/null
md5sum $T/arch/arm64/boot/Image 2>/dev/null
md5sum /userdisk/boot/Image
echo "== root /.config head =="
head -12 /.config 2>/dev/null
grep -n 'CONFIG_NR_CPUS' /.config 2>/dev/null
} > $OUT 2>&1
sync
cat $OUT
