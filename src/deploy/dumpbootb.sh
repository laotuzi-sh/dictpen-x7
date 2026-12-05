#!/bin/sh
dd if=/dev/mmcblk0p7 of=/userdisk/kbuild/Image.boot_b bs=1M 2>/dev/null
md5sum /userdisk/kbuild/Image.boot_a /userdisk/kbuild/Image.boot_b
ls -l /userdisk/kbuild/Image.boot_b
