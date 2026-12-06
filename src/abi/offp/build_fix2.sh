#!/bin/sh
ROOT=/userdisk/alpine/root
KD=/userdisk/kbuild/linux-5.10.160
LOG=/userdisk/offp/build3.log
AC=$KD/include/generated/autoconf.h
AUTO=$KD/include/config/auto.conf
exec >>$LOG 2>&1
echo "================ START $(date '+%H:%M:%S') ================"

mkdir -p $ROOT/userdisk $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
mountpoint -q $ROOT/userdisk || mount --bind /userdisk $ROOT/userdisk
mountpoint -q $ROOT/proc || mount -t proc proc $ROOT/proc
mountpoint -q $ROOT/sys || mount -t sysfs sys $ROOT/sys
mountpoint -q $ROOT/dev || mount --bind /dev $ROOT/dev
mountpoint -q $ROOT/tmp || mount --bind /tmp $ROOT/tmp

sed -i -e 's|^#define CONFIG_GENERIC_MSI_IRQ 1$|/* #undef CONFIG_GENERIC_MSI_IRQ */|' \
       -e 's|^#define CONFIG_BLK_CGROUP 1$|/* #undef CONFIG_BLK_CGROUP */|' $AC
sed -i -e '/^CONFIG_GENERIC_MSI_IRQ=/d' -e '/^CONFIG_BLK_CGROUP=/d' $AUTO
touch -d '2026-12-05 10:00:00' $KD/.config
touch $AUTO $KD/include/config/auto.conf.cmd
touch $AC
echo "align_undef_count=$(grep -cE '^/\* #undef CONFIG_(GENERIC_MSI_IRQ|BLK_CGROUP) \*/' $AC)"

b() {  # dir, targets...
  d=$1; shift
  echo "--- $d : $* $(date '+%H:%M:%S') ---"
  chroot $ROOT /bin/sh -c "export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; cd $KD && export ARCH=arm64 && rm -f $d/*.ko && nice -n 10 make -j1 M=$d CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules $*" >/tmp/one.log 2>&1
  rc=$?
  echo "rc=$rc $(date '+%H:%M:%S')"
  [ $rc -ne 0 ] && tail -20 /tmp/one.log
}

b lib sg_pool.ko
b drivers/scsi scsi_common.ko scsi_mod.ko sd_mod.ko
b fs/fat fat.ko vfat.ko
b fs/exfat exfat.ko
b fs/nls nls_cp437.ko
b drivers/usb/storage usb-storage.ko

echo "== VERIFY undef =="
grep -cE '^/\* #undef CONFIG_(GENERIC_MSI_IRQ|BLK_CGROUP) \*/' $AC
echo "== COPY =="
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  p=$KD/$f
  if [ -f "$p" ]; then cp -f "$p" /userdisk/usbmods/; echo "COPIED $f $(stat -c %s $p)"; else echo "MISSING $f"; fi
done
sync
echo "================ DONE $(date '+%H:%M:%S') ================"
