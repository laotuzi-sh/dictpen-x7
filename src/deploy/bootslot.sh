#!/bin/sh
echo "== BY-NAME =="
ls -l /dev/block/by-name/ 2>/dev/null | head -30
echo "== DF =="
df -h /userdisk | tail -1
echo "== MD5 A =="
md5sum /userdisk/kbuild/Image.boot_a
echo "== PARTITIONS =="
cat /proc/partitions
