#!/bin/sh
ROOT=/userdisk/alpine/root
KD=/userdisk/kbuild/linux-5.10.160
mkdir -p $ROOT/userdisk $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
mountpoint -q $ROOT/userdisk || mount --bind /userdisk $ROOT/userdisk
mountpoint -q $ROOT/proc || mount -t proc proc $ROOT/proc
mountpoint -q $ROOT/sys || mount -t sysfs sys $ROOT/sys
mountpoint -q $ROOT/dev || mount --bind /dev $ROOT/dev
mountpoint -q $ROOT/tmp || mount --bind /tmp $ROOT/tmp

# 只重编 offp
N=$(dmesg | grep -c 'OFFP BEGIN')
chroot $ROOT /bin/sh -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /userdisk/kbuild/linux-5.10.160
export ARCH=arm64
rm -f offp/offp.o offp/offp.mod.o offp/offp.ko
export ARCH=arm64
make M=offp modules > /tmp/offp.log 2>&1 || { echo BUILD_FAIL; tail -12 /tmp/offp.log; exit 1; }
'
insmod $KD/offp/offp.ko 2>/dev/null
sleep 1
dmesg | grep 'OFFP' | awk -v n=$N 'BEGIN{c=0} /OFFP BEGIN/{c++} {if(c>n) print}' | grep -E 'sizeof\(device\)|device\.(class|groups|release|links|power|devt)|gendisk\.(fops|queue|private_data|flags|state)|sizeof\(gendisk\)|request_queue\.limits|sizeof\(request_queue\)|sizeof\(hd_struct\)'
