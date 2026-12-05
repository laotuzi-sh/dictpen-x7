#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp $ROOT/userdisk
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp
KD=/userdisk/kbuild/linux-5.10.160
echo "== BUILD LP =="
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make M=/userdisk/kbuild/lp CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules 2>&1 | tail -15
'
ls -l /userdisk/kbuild/lp/lp.ko 2>/dev/null || exit 1
echo "== RUN LP =="
insmod /userdisk/kbuild/lp/lp.ko 2>&1
dmesg | grep "LP " | tail -10
echo "== KERNEL blk_queue offsets =="
IMG=/userdisk/boot/Image
BASE=0xffffffc008108000
for sym in blk_queue_max_hw_sectors blk_queue_logical_block_size blk_queue_io_min blk_queue_discard_granularity blk_queue_physical_block_size; do
  A=$(grep -E " $sym\$" /proc/kallsyms | head -1 | cut -d' ' -f1)
  echo "---- $sym @ $A ----"
  [ -z "$A" ] && continue
  AA=$((0x$A)); S=$(printf '0x%x' $AA); E=$(printf '0x%x' $((AA+0xc0)))
  chroot $ROOT /usr/bin/objdump -D -b binary -m aarch64 --adjust-vma=$BASE --start-address=$S --stop-address=$E $IMG 2>/dev/null | grep -E "str|ldr|ret" | head -12
done
sync
echo DONE
