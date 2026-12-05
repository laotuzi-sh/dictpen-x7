#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

mkdir -p /userdisk/kbuild/slabprobe
cat > /userdisk/kbuild/slabprobe/Makefile <<"EOF"
obj-m := slabprobe.o
EOF
cat > /userdisk/kbuild/slabprobe/slabprobe.c <<"EOF"
#include <linux/module.h>
#include <linux/slab.h>

static void myctor(void *p) { }

static int __init sp_init(void)
{
	struct kmem_cache *a, *b, *c, *d, *e;

	pr_err("SLABDBG flags RECLAIM=%lx MEMSPREAD=%lx ACCOUNT=%lx RCU=%lx\n",
	       (unsigned long)SLAB_RECLAIM_ACCOUNT,
	       (unsigned long)SLAB_MEM_SPREAD,
	       (unsigned long)SLAB_ACCOUNT,
	       (unsigned long)SLAB_TYPESAFE_BY_RCU);
	a = kmem_cache_create("p_a", 64, 0, 0, NULL);
	b = kmem_cache_create("p_b", 64, 0, SLAB_RECLAIM_ACCOUNT, NULL);
	c = kmem_cache_create("p_c", 64, 0, SLAB_RECLAIM_ACCOUNT|SLAB_ACCOUNT, NULL);
	d = kmem_cache_create("p_d", 64, 0, SLAB_RECLAIM_ACCOUNT|SLAB_ACCOUNT, myctor);
	e = kmem_cache_create("p_e", 64, 0, SLAB_RECLAIM_ACCOUNT|SLAB_MEM_SPREAD, myctor);
	pr_err("SLABDBG a=%px b=%px c=%px d=%px e=%px\n", a, b, c, d, e);
	if (a) kmem_cache_destroy(a);
	if (b) kmem_cache_destroy(b);
	if (c) kmem_cache_destroy(c);
	if (d) kmem_cache_destroy(d);
	if (e) kmem_cache_destroy(e);
	return -EINVAL;
}
module_init(sp_init);
MODULE_LICENSE("GPL");
EOF
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j1 M=/userdisk/kbuild/slabprobe modules >/tmp/sp.log 2>&1 && echo SP_BUILD_OK || { echo SP_BUILD_FAIL; tail -20 /tmp/sp.log; }
'
insmod /userdisk/kbuild/slabprobe/slabprobe.ko 2>&1 | head -3
dmesg | grep SLABDBG | tail -4
