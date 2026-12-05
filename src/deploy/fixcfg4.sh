#!/bin/sh
# 第四轮：切断 SAS_ATTRS->BSGLIB->BSG 的 Kconfig 强制链，重建并检查
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64

echo === PATCH_KCONFIG ===
sed -i "/select BLK_DEV_BSGLIB/d" drivers/scsi/Kconfig
grep -n "BLK_DEV_BSGLIB" drivers/scsi/Kconfig || echo "no bsglib select left"

echo === CONFIG ===
scripts/config --file .config -d BLK_DEV_BSG -d BLK_DEV_BSGLIB -d SCSI_SAS_ATTRS
make olddefconfig >/tmp/olddef5.log 2>&1
sed -i "s/^CONFIG_PREEMPT=y/# CONFIG_PREEMPT is not set/" .config
sed -i "/^CONFIG_PREEMPT_NONE=/d" .config
echo CONFIG_PREEMPT_NONE=y >> .config
grep -E "^(CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|SCSI_SAS_ATTRS|BLK_SCSI_REQUEST|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS|NLS_CODEPAGE_437|PREEMPT_NONE|SMP)=|# CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|SCSI_SAS_ATTRS|NUMA|BLK_DEV_INTEGRITY) is not set)" .config

echo === PREPARE ===
make -j2 modules_prepare >/tmp/prep8.log 2>&1
echo PREP_RC=$?

echo === BUILD ===
for d in drivers/scsi lib fs/fat fs/exfat fs/nls drivers/usb/storage; do
  f=/tmp/b4_$(echo $d | tr "/" "_").log
  if make -j3 M=$d modules >$f 2>&1; then echo "BUILD_OK $d"; else echo "BUILD_FAIL $d"; tail -20 $f; fi
done

echo === ARTIFACTS ===
ls -l drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko 2>/dev/null
echo === UNDEF_KEY ===
echo "--scsi_mod--"
nm -u drivers/scsi/scsi_mod.ko 2>/dev/null | grep -E "bsg_|integrity|kmem_cache_alloc_node|sg_alloc_table_chained|scsi_command_size_tbl" || echo "none"
echo "--scsi_common--"
nm -u drivers/scsi/scsi_common.ko 2>/dev/null | head -20
echo "--sg_pool--"
nm -u lib/sg_pool.ko 2>/dev/null | head -20
echo "--usb-storage undef head--"
nm -u drivers/usb/storage/usb-storage.ko 2>/dev/null | head -30
echo === USBSTOR_LOG ===
tail -20 /tmp/b4_drivers_usb_storage.log
echo === NLS_PROBE ===
grep -E " (nls_register_charset|load_nls|nls_strnicmp)$" /proc/kallsyms | head
'
echo "=== FIXCFG4 DONE ==="
