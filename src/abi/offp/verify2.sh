#!/bin/sh
ROOT=/userdisk/alpine/root
KD=/userdisk/kbuild/linux-5.10.160
mountpoint -q $ROOT/userdisk || mount --bind /userdisk $ROOT/userdisk
mountpoint -q $ROOT/dev || mount --bind /dev $ROOT/dev
mountpoint -q $ROOT/proc || mount -t proc proc $ROOT/proc

echo "########## 1. 偏移复核 ##########"
chroot $ROOT /bin/sh -c "export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; cd $KD && export ARCH=arm64 && rm -f offp/offp.ko offp/offp.o && nice -n 10 make -j1 M=offp modules" >/tmp/o.log 2>&1 || { echo BUILD_FAIL; tail -5 /tmp/o.log; }
insmod $KD/offp/offp.ko 2>/dev/null; sleep 1
dmesg | grep OFFP | grep -E "sizeof\(device\)|device\.(class|release)|gendisk\.(fops|queue|private_data|flags|state)|request_queue\.limits|sizeof\(inode\)|i_count|i_data"
rmmod offp 2>/dev/null

echo "########## 2. 重载模块 ##########"
for m in usb_storage sd_mod scsi_mod scsi_common sg_pool exfat vfat fat nls_cp437; do
  grep -q "^$m " /proc/modules && { rmmod $m 2>/dev/null && echo "rmmod $m"; }
done
cd /userdisk/usbmods || exit 9
for m in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb-storage; do
  insmod ./$m.ko 2>/tmp/e; echo "insmod $m rc=$? $(cat /tmp/e)"
done

echo "########## 3. FAT 挂载读写测试 ##########"
mkdir -p /userdisk/vt
dd if=/dev/zero of=/userdisk/vt/t2.img bs=1M count=32 2>/dev/null
chroot $ROOT /sbin/mkfs.vfat -F 32 /userdisk/vt/t2.img >/dev/null 2>&1; echo "mkfs rc=$?"
LOOP=$(losetup -f); losetup $LOOP /userdisk/vt/t2.img && echo "attach $LOOP"
mkdir -p /userdisk/vt/m2
mount -t vfat $LOOP /userdisk/vt/m2 2>&1; echo "mount rc=$?"
echo "hello-dictpen" > /userdisk/vt/m2/hello.txt && echo "write ok"
ls -l /userdisk/vt/m2/
cat /userdisk/vt/m2/hello.txt
dd if=/dev/zero of=/userdisk/vt/m2/blob.bin bs=64k count=64 2>/dev/null && echo "8MB write ok"
sync
df -h /userdisk/vt/m2 | tail -1
umount /userdisk/vt/m2 && echo "umount ok"
losetup -d $LOOP && echo "detach ok"

echo "########## 4. 结论性日志 ##########"
dmesg | grep -iE "FAT-fs|Unable to handle|Oops|I/O error" | tail -6
echo "ALL_DONE"
