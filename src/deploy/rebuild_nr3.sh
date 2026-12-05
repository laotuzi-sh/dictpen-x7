#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp $ROOT/userdisk
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp
KD=/userdisk/kbuild/linux-5.10.160
sed -i 's/^CONFIG_NR_CPUS=256$/CONFIG_NR_CPUS=4/' $KD/include/config/auto.conf
grep -n 'CONFIG_NR_CPUS' $KD/include/config/auto.conf $KD/include/generated/autoconf.h
echo "== BUILD $(date +%H:%M:%S) =="
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
RC=0
for d in lib drivers/scsi fs/fat fs/exfat fs/nls drivers/usb/storage; do
  echo "=== $d ==="
  make M=$d clean >/dev/null 2>&1
  make -j2 M=$d CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules >/tmp/b5.log 2>&1 && echo OK || { echo FAIL; tail -25 /tmp/b5.log; RC=1; }
done
echo BUILD_RC=$RC
echo "== QUEUE CONST =="
objdump -dr drivers/usb/storage/usb-storage.ko 2>/dev/null | grep -B10 "bl.*queue_delayed_work_on" | grep -E "mov[[:space:]]+w0|add[[:space:]]+x2"
'
echo "== COPY =="
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  p=$KD/$f
  [ -f "$p" ] && cp -f "$p" /userdisk/usbmods/
done
sync
ls -l /userdisk/usbmods/
echo "== DONE $(date +%H:%M:%S) =="
