#!/bin/sh
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp $ROOT/userdisk
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

KD=/userdisk/kbuild/linux-5.10.160
sed -i 's/^CONFIG_NR_CPUS=256$/CONFIG_NR_CPUS=4/' $KD/.config
grep -n 'CONFIG_NR_CPUS' $KD/.config
echo "== REBUILD START $(date +%H:%M:%S) =="
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
make olddefconfig >/tmp/nr.log 2>&1 || echo OLDDEF_FAIL
grep -n "CONFIG_NR_CPUS" .config
RC=0
for d in lib drivers/scsi fs/fat fs/exfat fs/nls drivers/usb/storage; do
  echo "=== $d ==="
  make -j2 M=$d CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules >/tmp/b3.log 2>&1 && echo OK || { echo FAIL; tail -20 /tmp/b3.log; RC=1; }
done
echo BUILD_RC=$RC
echo "== QUEUE CONST CHECK =="
objdump -dr drivers/usb/storage/usb-storage.ko 2>/dev/null | grep -B8 "bl.*queue_delayed_work_on" | grep -E "mov[[:space:]]+w0|add[[:space:]]+x2"
'
echo "== COPY =="
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  p=$KD/$f
  [ -f "$p" ] && cp -f "$p" /userdisk/usbmods/ && echo "COPIED $f" || echo "MISSING $f"
done
sync
echo "== DONE $(date +%H:%M:%S) =="
