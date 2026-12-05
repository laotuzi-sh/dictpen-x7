#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

BASE=$(grep " _stext$" /proc/kallsyms | awk '{print $1}')
echo "BASE=$BASE"
for f in do_init_module free_module module_enable_ro layout_sections move_module load_module; do
  A=$(grep " $f$" /proc/kallsyms | awk '{print $1}')
  echo "SYM $f $A"
done

chroot $ROOT /bin/sh -c '
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
which objdump || echo no-objdump
objdump --version | head -1
'
