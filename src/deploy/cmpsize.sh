#!/bin/sh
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
echo === TOOLS ===
which readelf
which objdump
echo === REF ===
readelf -SW ref.ko | grep -i this
echo === TMOD ===
readelf -SW tmod/tmod.ko | grep -i this
echo === REF_HEX_HEAD ===
readelf -x .gnu.linkonce.this_module ref.ko 2>/dev/null | head -6
echo === TMOD_HEX_HEAD ===
readelf -x .gnu.linkonce.this_module tmod/tmod.ko 2>/dev/null | head -6
'
