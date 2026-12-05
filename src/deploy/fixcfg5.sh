#!/bin/sh
# 第五轮：重启后增量重编（-j2 防 OOM）
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
rm -f drivers/usb/storage/usb-storage.ko drivers/usb/storage/usb-storage.mod.c drivers/usb/storage/.usb-storage.ko.cmd

echo === CONFIG_NOW ===
grep -E "^(CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|SCSI_SAS_ATTRS|BLK_SCSI_REQUEST|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS|NLS_CODEPAGE_437|PREEMPT_NONE|SMP)=|# CONFIG_(BLK_DEV_BSG|BLK_DEV_BSGLIB|NUMA|BLK_DEV_INTEGRITY) is not set)" .config

echo === PREPARE ===
make -j2 modules_prepare >/tmp/prep9.log 2>&1
echo PREP_RC=$?

echo === BUILD_SCSI ===
if make -j2 M=drivers/scsi modules >/tmp/b5_scsi.log 2>&1; then echo SCSI_OK; else echo SCSI_FAIL; tail -20 /tmp/b5_scsi.log; fi
echo === BUILD_LIB ===
if make -j2 M=lib modules >/tmp/b5_lib.log 2>&1; then echo LIB_OK; else echo LIB_FAIL; tail -20 /tmp/b5_lib.log; fi
echo === BUILD_FS ===
for d in fs/fat fs/exfat fs/nls; do
  f=/tmp/b5_$(echo $d | tr "/" "_").log
  if make -j2 M=$d modules >$f 2>&1; then echo "FS_OK $d"; else echo "FS_FAIL $d"; tail -15 $f; fi
done
echo === BUILD_USBSTOR ===
if make -j1 M=drivers/usb/storage modules >/tmp/b5_usbstor.log 2>&1; then echo USBSTOR_OK; else echo USBSTOR_FAIL; tail -25 /tmp/b5_usbstor.log; fi

echo === ARTIFACTS ===
ls -l drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko drivers/usb/storage/uas.ko 2>/dev/null
echo === KEY_UNDEF ===
echo "--scsi_mod bsg/integrity/node/chained--"
nm -u drivers/scsi/scsi_mod.ko 2>/dev/null | grep -E "bsg_|integrity|kmem_cache_alloc_node|sg_alloc_table_chained|scsi_command_size_tbl" || echo none
echo "--scsi_common undef--"
nm -u drivers/scsi/scsi_common.ko 2>/dev/null | head -20
echo "--usb_storage undef--"
nm -u drivers/usb/storage/usb-storage.ko 2>/dev/null | head -30
echo === USBSTOR_LOG_TAIL ===
tail -15 /tmp/b5_usbstor.log
'
echo "=== FIXCFG5 DONE ==="
