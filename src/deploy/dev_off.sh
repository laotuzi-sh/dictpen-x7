#!/bin/sh
KD=/userdisk/kbuild/linux-5.10.160
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
OUT=/userdisk/diag/dev_off.txt
{
echo "== sd.c release assignment =="
grep -n -E "dev\.release|dev\.class|dev\.parent|dev_set_name|device_initialize|device_add\(|dev_set_drvdata" $KD/drivers/scsi/sd.c
echo "== driver core do_release =="
sed -n '/^static void device_release/,/^}/p' $KD/drivers/base/core.c
echo "== device.h struct device =="
awk '/^struct device \{/,/^\};/' $KD/include/linux/device.h | grep -E "^#|struct |void|u64|int |bool|const |dev_t|spinlock|unsigned" | head -120
echo "== configs of interest =="
grep -E "^(CONFIG_PINCTRL|CONFIG_NUMA|CONFIG_DMA_OPS|CONFIG_GENERIC_MSI_IRQ|CONFIG_GENERIC_MSI_IRQ_DOMAIN|CONFIG_PM|CONFIG_PM_SLEEP|CONFIG_DEBUG_LOCK_ALLOC|CONFIG_FAIL_MAKE_REQUEST|CONFIG_IOMMU_API|CONFIG_BLK_DEV_INTEGRITY|CONFIG_BLK_CGROUP|CONFIG_BLK_DEV_ZONED|CONFIG_BLK_WBT|CONFIG_BLK_DEV_BSG)=" $KD/include/config/auto.conf
echo "== vendor modules =="
ls /vendor/lib/modules 2>/dev/null | grep -E "sd_mod|usb-storage|scsi_mod|usb_storage|sg\.ko" 
} > $OUT 2>&1

dis() {
  SYM=$1; LEN=$2
  A=$(grep -E " $SYM\$" /proc/kallsyms | head -1 | cut -d' ' -f1)
  echo "---- $SYM @ $A ----" >> $OUT
  [ -z "$A" ] && return
  AA=$((0x$A)); S=$(printf '0x%x' $AA); E=$(printf '0x%x' $((AA+LEN)))
  chroot /userdisk/alpine/root /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=$S --stop-address=$E $IMG 2>/dev/null >> $OUT
}
{
echo "=== DISASM device_initialize ==="; dis device_initialize 0x120
echo "=== DISASM device_add ==="; dis device_add 0x220
echo "=== DISASM device_release ==="; dis device_release 0x140
echo "=== DISASM blk_rq_bio_prep ==="; dis blk_rq_bio_prep 0x100
echo "=== DISASM blk_mq_bio_to_request ==="; dis blk_mq_bio_to_request 0x140
} >> $OUT 2>&1
sync
echo DONE
