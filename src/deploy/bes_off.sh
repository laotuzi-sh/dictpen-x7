#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/userdisk
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
cp -f /vendor/lib/modules/bes2600.ko /userdisk/kbuild/bes2600_vendor.ko
sync
grep -E ' (delayed_work_timer_fn|__init_work|init_timer_key)$' /proc/kallsyms
chroot $ROOT /bin/sh -c 'export PATH=/usr/bin:/bin:/usr/sbin:/sbin; objdump -dr /userdisk/kbuild/bes2600_vendor.ko > /userdisk/kbuild/bes_dis.txt 2>&1; echo RC=$?'
sync
echo "== REFS =="
grep -n -B6 -A6 'delayed_work_timer_fn' /userdisk/kbuild/bes_dis.txt | head -80
echo "== END =="
