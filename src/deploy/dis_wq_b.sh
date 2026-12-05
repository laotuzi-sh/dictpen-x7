#!/bin/sh
ROOT=/userdisk/alpine/root
IMG=/userdisk/kbuild/Image.boot_b
mkdir -p $ROOT/proc $ROOT/sys $ROOT/dev $ROOT/tmp
grep -q " $ROOT/proc " /proc/mounts || mount -t proc proc $ROOT/proc 2>/dev/null
grep -q " $ROOT/dev " /proc/mounts || mount --bind /dev $ROOT/dev 2>/dev/null
grep -q " $ROOT/userdisk " /proc/mounts || mount --bind /userdisk $ROOT/userdisk 2>/dev/null
chroot $ROOT /bin/sh -c '
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
echo "===== queue_delayed_work_on region ====="
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc008139580 --stop-address=0xffffffc008139700 '"$IMG"' 2>&1 | head -80
echo "===== add_timer_on ====="
objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc00817a184 --stop-address=0xffffffc00817a240 '"$IMG"' 2>&1 | head -50
'
echo "== DONE =="
