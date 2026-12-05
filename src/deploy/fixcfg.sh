#!/bin/sh
# 对齐厂商内核配置指纹后重建存储模块
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
scripts/config --file .config \
  -d NUMA -d BLK_DEV_BSG -d BLK_DEV_INTEGRITY -m BLK_SCSI_REQUEST \
  -m SCSI -m BLK_DEV_SD -m USB_STORAGE -m FAT_FS -m VFAT_FS -m EXFAT_FS -m NLS_CODEPAGE_437
make olddefconfig >/tmp/olddef.log 2>&1
sed -i "s/^CONFIG_PREEMPT=y/# CONFIG_PREEMPT is not set/" .config
sed -i "/^CONFIG_PREEMPT_NONE=/d" .config
echo CONFIG_PREEMPT_NONE=y >> .config
echo "=== CONFIG CHECK ==="
grep -E "^(CONFIG_(NUMA|BLK_DEV_BSG|BLK_DEV_INTEGRITY|BLK_SCSI_REQUEST|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS|NLS_CODEPAGE_437|PREEMPT_NONE|PREEMPT|SMP|MODULE_UNLOAD)=|# CONFIG_(NUMA|BLK_DEV_BSG|BLK_DEV_INTEGRITY) is not set)" .config
echo "=== MODULES_PREPARE ==="
make -j2 modules_prepare >/tmp/prep5.log 2>&1
echo PREP_RC=$?
tail -3 /tmp/prep5.log
'
echo "=== FIXCFG DONE ==="
