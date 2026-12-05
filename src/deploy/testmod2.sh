#!/bin/sh
# tmod v2：注册测试文件系统
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

echo "=== PREV_DMESG ==="
dmesg | grep -i TMOD || echo no-tmod-print

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
mkdir -p /userdisk/kbuild/tmod
cat > /userdisk/kbuild/tmod/tmod.c <<"EOF"
#include <linux/module.h>
#include <linux/fs.h>
#include <linux/printk.h>

static struct file_system_type tfs = {
	.owner = THIS_MODULE,
	.name = "tfs",
};

static int __init tinit(void)
{
	int r = register_filesystem(&tfs);
	pr_err("TMOD_INIT_RAN r=%d\n", r);
	return r;
}

static void __exit texit(void)
{
	unregister_filesystem(&tfs);
}

module_init(tinit);
module_exit(texit);
MODULE_LICENSE("GPL");
EOF
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j1 M=/userdisk/kbuild/tmod modules >/tmp/tmod2.log 2>&1 && echo TMOD2_BUILD_OK || { echo TMOD2_BUILD_FAIL; tail -10 /tmp/tmod2.log; }
'
echo "=== RMMOD_OLD ==="
rmmod tmod 2>/dev/null && echo removed || echo not-loaded
echo "=== INSMOD2 ==="
insmod /userdisk/kbuild/tmod/tmod.ko && echo tmod2_ins_ok || echo tmod2_ins_fail
echo "=== DMESG ==="
dmesg | grep -i TMOD || echo no-tmod-print
echo "=== FILESYSTEMS ==="
cat /proc/filesystems
