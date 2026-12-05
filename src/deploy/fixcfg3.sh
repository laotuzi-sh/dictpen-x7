#!/bin/sh
# 第三轮：修正 obj-y/obj-m 冲突，确认 BSG 关闭，重建 scsi_common/sg_pool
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

echo === PATCH_MAKEFILES ===
sed -i "/scsi_common.o/d" drivers/scsi/Makefile
echo "obj-m += scsi_common.o" >> drivers/scsi/Makefile
sed -i "/sg_pool.o/d" lib/Makefile
echo "obj-m += sg_pool.o" >> lib/Makefile
tail -2 drivers/scsi/Makefile
tail -2 lib/Makefile

echo === CONFIG ===
scripts/config --file .config -d BLK_DEV_BSG -d BLK_DEV_BSGLIB -d SCSI_SAS_ATTRS -d SCSI_SAS_LIBSAS
make olddefconfig >/tmp/olddef4.log 2>&1
sed -i "s/^CONFIG_PREEMPT=y/# CONFIG_PREEMPT is not set/" .config
sed -i "/^CONFIG_PREEMPT_NONE=/d" .config
echo CONFIG_PREEMPT_NONE=y >> .config
grep -E "^(CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|SCSI_SAS_ATTRS|BLK_SCSI_REQUEST|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS|NLS_CODEPAGE_437|PREEMPT_NONE|SMP)=|# CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|SCSI_SAS_ATTRS|NUMA|BLK_DEV_INTEGRITY) is not set)" .config

echo === PREPARE ===
make -j2 modules_prepare >/tmp/prep7.log 2>&1
echo PREP_RC=$?

echo === BUILD ===
for d in drivers/scsi lib fs/fat fs/exfat fs/nls drivers/usb/storage; do
  f=/tmp/b3_$(echo $d | tr "/" "_").log
  if make -j3 M=$d modules >$f 2>&1; then echo "BUILD_OK $d"; else echo "BUILD_FAIL $d"; tail -15 $f; fi
done

echo === ARTIFACTS ===
ls -l drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko 2>/dev/null
echo === VERMAGIC ===
for k in drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  [ -f "$k" ] && echo "$k: $(strings $k | grep -m1 vermagic)"
done
echo === UNDEF_SCSI_MOD ===
nm -u drivers/scsi/scsi_mod.ko 2>/dev/null | head -40
echo === NLS_IN_KERNEL ===
grep -E " (nls_register_cp|utf8s_to_utf16s|nls_strnicmp)$" /proc/kallsyms | head
'
echo "=== FIXCFG3 DONE ==="
