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
grep -q FATDBG fs/fat/cache.c || sed -i '/if (fat_cache_cachep == NULL)/i\	pr_err("FATDBG cachep=%px\\n", fat_cache_cachep);' fs/fat/cache.c
grep -q FATDBG fs/fat/inode.c || sed -i '/if (fat_inode_cachep == NULL)/i\	pr_err("FATDBG inodep=%px\\n", fat_inode_cachep);' fs/fat/inode.c
grep -n FATDBG fs/fat/cache.c fs/fat/inode.c

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j2 M=fs/fat modules >/tmp/fatdbg.log 2>&1 && echo FAT_BUILD_OK || { echo FAT_BUILD_FAIL; tail -20 /tmp/fatdbg.log; }
'
cp -f $KD/fs/fat/fat.ko /userdisk/usbmods/fat.ko
rmmod fat 2>/dev/null
insmod /userdisk/usbmods/fat.ko 2>&1 && echo INS_OK || echo INS_FAIL
dmesg | grep -E "FATDBG|fat" | tail -6
