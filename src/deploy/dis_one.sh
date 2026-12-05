#!/bin/sh
echo START
chroot /userdisk/alpine/root /bin/sh -c 'export PATH=/usr/bin:/bin:/usr/sbin:/sbin; objdump -D -b binary -m aarch64 --adjust-vma=0xffffffc008108800 --start-address=0xffffffc008139580 --stop-address=0xffffffc008139700 /userdisk/kbuild/Image.boot_b > /userdisk/kbuild/dis_b1.txt 2>&1'
echo "OBJRC=$?"
sync
ls -l /userdisk/kbuild/dis_b1.txt
head -60 /userdisk/kbuild/dis_b1.txt
echo END
