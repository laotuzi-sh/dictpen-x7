#!/bin/sh
ROOT=/userdisk/alpine/root
IMG=/userdisk/kbuild/Image.boot_a
[ -f "$IMG" ] || IMG=/userdisk/boot/Image
ls -l "$IMG"
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc 2>/dev/null
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev 2>/dev/null
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk 2>/dev/null
chroot $ROOT /bin/sh -c '
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc008139400 --stop-address=0xffffffc008139700 '"$IMG"' 2>&1 | grep -vE "^$" | head -160
'
echo "== DONE =="
