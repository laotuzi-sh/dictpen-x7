#!/bin/sh
# 按依赖顺序加载 USB 存储模块（幂等）
MOD=/userdisk/usbmods
for f in sg_pool scsi_common scsi_mod sd_mod nls_cp437 fat vfat exfat usb-storage; do
  [ -f "$MOD/$f.ko" ] || continue
  if ! grep -q "^$(echo $f | tr '-' '_') " /proc/modules; then
    insmod "$MOD/$f.ko" 2>/dev/null
  fi
done
