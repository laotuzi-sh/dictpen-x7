#!/bin/sh
# 验证模块 init 是否执行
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
mkdir -p /userdisk/kbuild/tmod
cat > /userdisk/kbuild/tmod/tmod.c <<"EOF"
#include <linux/module.h>
#include <linux/printk.h>
static int __init tinit(void)
{
	pr_info("TMOD_INIT_RAN\n");
	return 0;
}
static void __exit texit(void) {}
module_init(tinit);
module_exit(texit);
MODULE_LICENSE("GPL");
EOF
cat > /userdisk/kbuild/tmod/Makefile <<"EOF"
obj-m := tmod.o
EOF
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j1 M=/userdisk/kbuild/tmod modules >/tmp/tmod.log 2>&1 && echo TMOD_BUILD_OK || { echo TMOD_BUILD_FAIL; tail -10 /tmp/tmod.log; }
echo "=== VFAT_SYMBOLS ==="
nm fs/fat/vfat.ko 2>/dev/null | grep -E "init_module|init_vfat" || echo nm-miss
'
echo "=== KALLSYMS ==="
grep -E " (register_filesystem|unregister_filesystem)$" /proc/kallsyms || echo no-register-symbol
echo "=== TMOD_INSMOD ==="
insmod /userdisk/kbuild/tmod/tmod.ko && echo tmod_ins_ok || echo tmod_ins_fail
dmesg | tail -3
