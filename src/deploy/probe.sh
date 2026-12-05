#!/bin/sh
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

mkdir -p /userdisk/kbuild/probe
cat > /userdisk/kbuild/probe/Makefile <<"EOF"
obj-m := probe.o
EOF
cat > /userdisk/kbuild/probe/probe.c <<"EOF"
#include <linux/module.h>
#include <linux/fs.h>
#include <linux/mutex.h>
#include <linux/kobject.h>

#define M(n, expr) char p_##n[(expr) + 1]

M(sz_module, sizeof(struct module));
M(sz_module_layout, sizeof(struct module_layout));
M(sz_module_kobject, sizeof(struct module_kobject));
M(sz_mod_arch, sizeof(struct mod_arch_specific));
M(sz_mod_kallsyms, sizeof(struct mod_kallsyms));
M(sz_mutex, sizeof(struct mutex));
M(sz_kobject, sizeof(struct kobject));
M(off_state, offsetof(struct module, state));
M(off_mkobj, offsetof(struct module, mkobj));
M(off_modinfo_attrs, offsetof(struct module, modinfo_attrs));
M(off_version, offsetof(struct module, version));
M(off_syms, offsetof(struct module, syms));
M(off_num_syms, offsetof(struct module, num_syms));
M(off_param_lock, offsetof(struct module, param_lock));
M(off_kp, offsetof(struct module, kp));
M(off_num_gpl_syms, offsetof(struct module, num_gpl_syms));
M(off_using_gplonly, offsetof(struct module, using_gplonly_symbols));
M(off_async_probe, offsetof(struct module, async_probe_requested));
M(off_gpl_future_syms, offsetof(struct module, gpl_future_syms));
M(off_num_exentries, offsetof(struct module, num_exentries));
M(off_extable, offsetof(struct module, extable));
M(off_init, offsetof(struct module, init));
M(off_core_layout, offsetof(struct module, core_layout));
M(off_init_layout, offsetof(struct module, init_layout));
M(off_arch, offsetof(struct module, arch));
M(off_taints, offsetof(struct module, taints));
M(off_kallsyms, offsetof(struct module, kallsyms));
M(off_core_kallsyms, offsetof(struct module, core_kallsyms));
M(off_sect_attrs, offsetof(struct module, sect_attrs));
M(off_args, offsetof(struct module, args));
M(off_percpu, offsetof(struct module, percpu));
M(off_noinstr, offsetof(struct module, noinstr_text_start));
M(off_source_list, offsetof(struct module, source_list));
M(off_exit, offsetof(struct module, exit));
M(off_refcnt, offsetof(struct module, refcnt));
EOF

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make -j1 M=/userdisk/kbuild/probe modules >/tmp/probe.log 2>&1 && echo PROBE_BUILD_OK || { echo PROBE_BUILD_FAIL; tail -20 /tmp/probe.log; exit 1; }
'
echo "=== SIZES ==="
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin:/usr/sbin:/sbin; readelf -sW /userdisk/kbuild/probe/probe.ko | grep " p_" | awk "{print \$3, \$8}"'
