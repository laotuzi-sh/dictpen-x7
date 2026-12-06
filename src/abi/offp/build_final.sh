#!/bin/sh
ROOT=/userdisk/alpine/root
KD=/userdisk/kbuild/linux-5.10.160
AC=$KD/include/generated/autoconf.h
AUTO=$KD/include/config/auto.conf
LOG=/userdisk/offp/build_final.log
exec >>$LOG 2>&1
echo "=============== START $(date '+%F %T') ==============="

mkdir -p $ROOT/userdisk $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
mountpoint -q $ROOT/userdisk || mount --bind /userdisk $ROOT/userdisk
mountpoint -q $ROOT/proc || mount -t proc proc $ROOT/proc
mountpoint -q $ROOT/sys || mount -t sysfs sys $ROOT/sys
mountpoint -q $ROOT/dev || mount --bind /dev $ROOT/dev
mountpoint -q $ROOT/tmp || mount --bind /tmp $ROOT/tmp

# 对齐内核真实布局：这三项内核均为关闭
for k in GENERIC_MSI_IRQ BLK_CGROUP CGROUP_WRITEBACK; do
  sed -i "s|^#define CONFIG_$k 1$|/* #undef CONFIG_$k */|" $AC
  sed -i "/^CONFIG_$k=/d" $AUTO
done
# rwsem 优化项恢复（内核默认开启，实测不改变尺寸）
sed -i 's|^/\* #undef CONFIG_RWSEM_SPIN_ON_OWNER \*/$|#define CONFIG_RWSEM_SPIN_ON_OWNER 1|' $AC
echo "undef_status: msi=$(grep -c 'undef CONFIG_GENERIC_MSI_IRQ' $AC) cg=$(grep -c 'undef CONFIG_BLK_CGROUP' $AC) cwb=$(grep -c 'undef CONFIG_CGROUP_WRITEBACK' $AC)"

touch -d '2026-12-05 10:00:00' $KD/.config
touch $AUTO $KD/include/config/auto.conf.cmd $AC

b() {
  d=$1; shift
  echo "--- $d : $* $(date '+%T') ---"
  chroot $ROOT /bin/sh -c "export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; cd $KD && export ARCH=arm64 && rm -f $d/*.ko && nice -n 10 make -j1 M=$d CONFIG_ZSTD_COMPRESS=n CONFIG_ZSTD_DECOMPRESS=n CONFIG_LZO_COMPRESS=n CONFIG_LZO_DECOMPRESS=n CONFIG_XZ_DEC=n modules $*" >/tmp/bf1.log 2>&1
  rc=$?
  echo "rc=$rc $(date '+%T')"
  [ $rc -ne 0 ] && tail -15 /tmp/bf1.log
}

# 强制重编：删掉旧对象，避免沿用旧布局产物
rm -f $KD/drivers/scsi/{scsi_common,scsi_mod,sd_mod}.o $KD/drivers/scsi/scsi_mod.o
rm -f $KD/fs/fat/{fat,vfat}.o $KD/fs/exfat/exfat.o $KD/fs/nls/nls_cp437.o $KD/lib/sg_pool.o
rm -f $KD/drivers/usb/storage/usb-storage.o

b drivers/scsi scsi_common.ko scsi_mod.ko sd_mod.ko
b fs/fat fat.ko vfat.ko
b fs/exfat exfat.ko
b fs/nls nls_cp437.ko
b lib sg_pool.ko
b drivers/usb/storage usb-storage.ko

echo "== COPY =="
for f in lib/sg_pool.ko drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko \
         fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  p=$KD/$f
  if [ -f "$p" ]; then cp -f "$p" /userdisk/usbmods/; echo "COPIED $f $(stat -c %s $p)"; else echo "MISSING $f"; fi
done
sync
echo "=============== DONE $(date '+%F %T') ==============="
