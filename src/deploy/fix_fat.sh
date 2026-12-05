#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

KD=/userdisk/kbuild/linux-5.10.160
cd $KD
# 去掉调试打印
sed -i '/FATDBG/d' fs/fat/cache.c fs/fat/inode.c
# 厂商内核拒绝 SLAB_ACCOUNT，去掉
sed -i 's/(SLAB_RECLAIM_ACCOUNT|SLAB_ACCOUNT)/SLAB_RECLAIM_ACCOUNT/' fs/fat/inode.c
grep -n "fat_inode_cachep = kmem_cache_create" -A3 fs/fat/inode.c

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j2 M=fs/fat modules >/tmp/fatfix.log 2>&1 && echo FAT_BUILD_OK || { echo FAT_BUILD_FAIL; tail -20 /tmp/fatfix.log; }
'
cp -f $KD/fs/fat/fat.ko /userdisk/usbmods/fat.ko
cp -f $KD/fs/fat/vfat.ko /userdisk/usbmods/vfat.ko
rmmod fat 2>/dev/null
insmod /userdisk/usbmods/fat.ko 2>&1 && echo FAT_INS_OK || echo FAT_INS_FAIL
insmod /userdisk/usbmods/vfat.ko 2>&1 && echo VFAT_INS_OK || echo VFAT_INS_FAIL
echo "=== FS ==="
cat /proc/filesystems
echo "=== MODS ==="
grep -E "^(fat|vfat|exfat|usb_storage|scsi_mod|sd_mod|nls_cp437)" /proc/modules
