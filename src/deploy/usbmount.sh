#!/bin/sh
# U 盘/移动硬盘热插拔自动挂载到 /userdisk/usb
BASE=/userdisk/usb
LOG=/userdisk/diag/usbmount.log
mkdir -p "$BASE" /userdisk/diag

log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

log "watcher start pid=$$"
while true; do
  for d in /dev/sd[a-z]; do
    [ -b "$d" ] || continue
    # 有分区则挂分区，否则挂整盘
    parts=""
    for p in "$d"[0-9]*; do
      [ -b "$p" ] && parts="$parts $p"
    done
    [ -n "$parts" ] || parts="$d"
    for p in $parts; do
      name=$(basename "$p")
      mp="$BASE/$name"
      if ! grep -q " $mp " /proc/mounts; then
        mkdir -p "$mp"
        if mount -t vfat -o iocharset=utf8,umask=000 "$p" "$mp" 2>/dev/null; then
          log "mounted $p -> $mp (vfat)"
        elif mount -t exfat -o iocharset=utf8,umask=000 "$p" "$mp" 2>/dev/null; then
          log "mounted $p -> $mp (exfat)"
        else
          rmdir "$mp" 2>/dev/null
        fi
      fi
    done
  done
  # 设备拔出：卸载失效挂载点
  for mp in "$BASE"/*; do
    [ -d "$mp" ] || continue
    if grep -q " $mp " /proc/mounts; then
      dev=$(awk -v m="$mp" '$2==m{print $1}' /proc/mounts)
      if [ ! -b "$dev" ]; then
        umount "$mp" 2>/dev/null && log "unmounted $mp (device gone)"
        rmdir "$mp" 2>/dev/null
      fi
    fi
  done
  sleep 2
done
