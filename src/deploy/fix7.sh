#!/bin/sh
# 第七轮：对齐 USER_NS/SECURITY，补 module.h，重编并重载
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

echo === PATCH_MODULE_H ===
grep -q "linux/module.h" drivers/scsi/scsi_common.c || sed -i "1i #include <linux/module.h>" drivers/scsi/scsi_common.c
head -3 drivers/scsi/scsi_common.c
grep -n "MODULE_LICENSE" drivers/scsi/scsi_common.c || echo "MODULE_LICENSE(\"GPL\");" >> drivers/scsi/scsi_common.c
tail -1 drivers/scsi/scsi_common.c

echo === CONFIG_ALIGN ===
scripts/config --file .config -d USER_NS -d SECURITY
make olddefconfig >/tmp/olddef7.log 2>&1
sed -i "s/^CONFIG_PREEMPT=y/# CONFIG_PREEMPT is not set/" .config
sed -i "/^CONFIG_PREEMPT_NONE=/d" .config
echo CONFIG_PREEMPT_NONE=y >> .config
grep -E "^(CONFIG_(USER_NS|SECURITY|BLK_DEV_BSG|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS|NLS_CODEPAGE_437|PREEMPT_NONE|SMP)=|# CONFIG_(USER_NS|SECURITY|BLK_DEV_BSG|NUMA|BLK_DEV_INTEGRITY) is not set)" .config

echo === PREPARE ===
make -j2 modules_prepare >/tmp/prep10.log 2>&1
echo PREP_RC=$?

FAIL=0
build() {
  d=$1
  f=/tmp/b7_$(echo $d | tr "/" "_").log
  if make -j2 M=$d modules >$f 2>&1; then echo "OK $d"; else echo "FAIL $d"; tail -15 $f; FAIL=1; fi
}
echo === BUILD ===
build drivers/scsi
build lib
build fs/fat
build fs/exfat
build fs/nls
build drivers/usb/storage

echo === ARTIFACTS ===
ls -l drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko 2>/dev/null
echo === UNDEF_CHECK ===
nm -u drivers/scsi/scsi_mod.ko 2>/dev/null | grep -E "bsg_|integrity|kmem_cache_alloc_node|scsi_command_size_tbl|sg_alloc_table_chained" || echo scsi_mod_clean
echo "--fat--"
nm -u fs/fat/fat.ko 2>/dev/null | grep -E "make_kuid|security_inode_setattr|unload_nls|sb_min_blocksize" || echo fat_clean
echo "--vfat--"
nm -u fs/fat/vfat.ko 2>/dev/null | grep -E "make_kuid|security_inode_setattr|fat_detach" || echo vfat_ok_expected_fat_dep
echo "--exfat--"
nm -u fs/exfat/exfat.ko 2>/dev/null | grep -E "make_kuid|security_inode_setattr" || echo exfat_clean
[ $FAIL -eq 0 ] || exit 1
echo BUILD_ALL_OK
'
echo "=== FIX7 BUILD DONE ==="
