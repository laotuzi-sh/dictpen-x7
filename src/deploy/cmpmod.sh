#!/bin/sh
# 对比厂商模块与自编模块的 struct module 尺寸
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
cd /userdisk/kbuild
echo "=== VENDOR REF (bes2600) ==="
readelf -S ref.ko | grep -A1 "this_module"
echo "=== TMOD ==="
readelf -S tmod/tmod.ko | grep -A1 "this_module"
echo "=== VENDOR VERMAGIC ==="
strings ref.ko | grep -m1 vermagic
echo "=== VENDOR MODINFO ==="
readelf -p .modinfo ref.ko 2>/dev/null | head -20
echo "=== OUR VERMAGIC ==="
strings tmod/tmod.ko | grep -m1 vermagic
'
