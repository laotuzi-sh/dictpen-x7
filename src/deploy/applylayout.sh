#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

cd /userdisk/kbuild/linux-5.10.160
[ -f include/linux/module.h.bak ] || cp include/linux/module.h include/linux/module.h.bak
cp /userdisk/kbuild/module_patched.h include/linux/module.h
echo HEADER_INSTALLED

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j1 M=/userdisk/kbuild/tmod modules >/tmp/tmod3.log 2>&1 && echo TMOD3_BUILD_OK || { echo TMOD3_BUILD_FAIL; tail -20 /tmp/tmod3.log; }
echo === SECT ===
readelf -SW /userdisk/kbuild/tmod/tmod.ko | grep -i this
echo === RELA ===
readelf -rW /userdisk/kbuild/tmod/tmod.ko | grep -A3 this_module
'
echo === INSMOD ===
rmmod tmod 2>/dev/null && echo rmmod_ok || echo not_loaded
insmod /userdisk/kbuild/tmod/tmod.ko && echo INS_OK || echo INS_FAIL
echo === DMESG ===
dmesg | grep -i TMOD || echo no-tmod-print
echo === FS ===
grep tfs /proc/filesystems || echo no-tfs
