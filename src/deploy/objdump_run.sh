#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc00818f2f4 --stop-address=0xffffffc00818f8c4 /userdisk/kbuild/Image.boot_a > /userdisk/kbuild/dis_fl.txt 2>&1
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc00818f8c4 --stop-address=0xffffffc008190ac4 /userdisk/kbuild/Image.boot_a > /userdisk/kbuild/dis_load.txt 2>&1
'
wc -l /userdisk/kbuild/dis_fl.txt /userdisk/kbuild/dis_load.txt
