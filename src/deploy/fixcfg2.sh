#!/bin/sh
# 第二轮：消除 bsg 依赖、自备 scsi_common/sg_pool 模块，重编
set -e
ROOT=/userdisk/alpine/root
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc
grep -q " $ROOT/sys " /proc/mounts || mount -t sysfs sys $ROOT/sys
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk
grep -q " $ROOT/tmp " /proc/mounts || mount --bind /tmp $ROOT/tmp

chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64

echo === PATCH_TABLE ===
if ! grep -q "const unsigned char scsi_command_size_tbl" drivers/scsi/scsi_common.c; then
cat >> drivers/scsi/scsi_common.c <<"EOF"

/* Local addition: command size table for external SCSI core module build */
const unsigned char scsi_command_size_tbl[8] = {
	6, 10, 10, 12,
	16, 12, 10, 10
};
EXPORT_SYMBOL(scsi_command_size_tbl);
EOF
echo appended
else
echo present
fi

echo === PATCH_MAKEFILES ===
grep -q "^obj-m += scsi_common.o" drivers/scsi/Makefile || echo "obj-m += scsi_common.o" >> drivers/scsi/Makefile
grep -q "^obj-m += sg_pool.o" lib/Makefile || echo "obj-m += sg_pool.o" >> lib/Makefile
tail -2 drivers/scsi/Makefile
tail -2 lib/Makefile

echo === CONFIG ===
scripts/config --file .config -d SCSI_SAS_ATTRS -d BLK_DEV_BSGLIB -d BLK_DEV_BSG
make olddefconfig >/tmp/olddef2.log 2>&1
sed -i "s/^CONFIG_PREEMPT=y/# CONFIG_PREEMPT is not set/" .config
sed -i "/^CONFIG_PREEMPT_NONE=/d" .config
echo CONFIG_PREEMPT_NONE=y >> .config
grep -E "^(CONFIG_(SCSI_SAS_ATTRS|BLK_DEV_BSGLIB|BLK_DEV_BSG|BLK_SCSI_REQUEST|SCSI|SCSI_MOD|BLK_DEV_SD|USB_STORAGE|FAT_FS|VFAT_FS|EXFAT_FS|NLS_CODEPAGE_437|NUMA|PREEMPT_NONE|SMP|SG_POOL)=|# CONFIG_(BLK_DEV_BSG|NUMA|BLK_DEV_INTEGRITY) is not set)" .config

echo === PREPARE ===
make -j2 modules_prepare >/tmp/prep6.log 2>&1
echo PREP_RC=$?

echo === BUILD ===
for d in drivers/scsi lib fs/fat fs/exfat fs/nls drivers/usb/storage; do
  f=/tmp/bld_$(echo $d | tr "/" "_").log
  if make -j3 M=$d modules >$f 2>&1; then
    echo "BUILD_OK $d"
  else
    echo "BUILD_FAIL $d"
    tail -15 $f
  fi
done

echo === ARTIFACTS ===
ls -l drivers/scsi/*.ko lib/*.ko fs/fat/*.ko fs/exfat/*.ko fs/nls/nls_cp437.ko drivers/usb/storage/*.ko 2>/dev/null
echo === VERMAGIC ===
for k in drivers/scsi/scsi_common.ko drivers/scsi/scsi_mod.ko drivers/scsi/sd_mod.ko lib/sg_pool.ko fs/fat/fat.ko fs/fat/vfat.ko fs/exfat/exfat.ko fs/nls/nls_cp437.ko drivers/usb/storage/usb-storage.ko; do
  [ -f "$k" ] && echo "$k: $(strings $k | grep -m1 vermagic)"
done
'
echo "=== FIXCFG2 DONE ==="
