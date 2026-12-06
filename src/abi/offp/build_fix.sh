#!/bin/sh
ROOT=/userdisk/alpine/root
KD=/userdisk/kbuild/linux-5.10.160
AC=$KD/include/generated/autoconf.h
AUTO=$KD/include/config/auto.conf

mkdir -p $ROOT/userdisk $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
mountpoint -q $ROOT/userdisk || mount --bind /userdisk $ROOT/userdisk
mountpoint -q $ROOT/proc || mount -t proc proc $ROOT/proc
mountpoint -q $ROOT/sys || mount -t sysfs sys $ROOT/sys
mountpoint -q $ROOT/dev || mount --bind /dev $ROOT/dev
mountpoint -q $ROOT/tmp || mount --bind /tmp $ROOT/tmp

align() {
  sed -i -e 's|^#define CONFIG_GENERIC_MSI_IRQ 1$|/* #undef CONFIG_GENERIC_MSI_IRQ */|' \
         -e 's|^#define CONFIG_BLK_CGROUP 1$|/* #undef CONFIG_BLK_CGROUP */|' $AC
  sed -i -e '/^CONFIG_GENERIC_MSI_IRQ=/d' -e '/^CONFIG_BLK_CGROUP=/d' $AUTO
  touch -d '2026-12-05 10:00:00' $KD/.config
  touch $AUTO $KD/include/config/auto.conf.cmd
  touch $AC
}

echo "== ALIGN =="
align
grep -cE '^/\* #undef CONFIG_(GENERIC_MSI_IRQ|BLK_CGROUP) \*/' $AC

echo "== BUILD =="
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160 || exit 9
export ARCH=arm64
RC=0
for d in lib drivers/scsi fs/fat fs/exfat fs/nls drivers/usb/storage; do
  make M=$d clean >/dev/null 2>&1
  if make -j2 M=$d CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules >/tmp/bf_$(basename $d).log 2>&1; then
    echo "OK $d"
  else
    echo "FAIL $d"; tail -15 /tmp/bf_$(basename $d).log; RC=1
  fi
done
echo "BUILD_RC=$RC"
echo "== VERIFY undef still in place =="
grep -cE "^/\* #undef CONFIG_(GENERIC_MSI_IRQ|BLK_CGROUP) \*/" include/generated/autoconf.h
'
echo "== COPY =="
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko drivers/usb/storage/uas.ko; do
  p=$KD/$f
  if [ -f "$p" ]; then cp -f "$p" /userdisk/usbmods/; echo "COPIED $f $(stat -c %s $p)"; else echo "MISSING $f"; fi
done
sync
