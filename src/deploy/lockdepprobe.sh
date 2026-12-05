#!/bin/sh
echo "== UPTIME/MODS =="
uptime
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== LOCKDEP PROBE =="
ls /proc/lockdep* 2>/dev/null || echo no-lockdep-proc
grep -c 'lockdep' /proc/kallsyms
grep -m3 -E ' (lockdep_init_map|lock_acquire|lockdep_register_key)$' /proc/kallsyms
echo "== WORKQUEUE SYMS =="
grep -m5 -E ' (queue_delayed_work_on|__queue_delayed_work|add_timer_on)$' /proc/kallsyms
echo "== IMAGE =="
ls -l /userdisk/kbuild/linux-5.10.160/arch/arm64/boot/Image 2>/dev/null || find /userdisk -maxdepth 4 -name Image 2>/dev/null | head
echo "== DONE =="
