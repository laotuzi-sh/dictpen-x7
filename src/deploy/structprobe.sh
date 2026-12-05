#!/bin/sh
echo "=== UNAME ==="; uname -a; uptime
echo "=== CONFIGGZ ==="; ls -l /proc/config.gz 2>/dev/null || echo none
echo "=== MODH_COND ==="
awk '/^struct module \{/,/^\};/' /userdisk/kbuild/linux-5.10.160/include/linux/module.h | grep -n "CONFIG_" 
echo "=== MODH_TAIL ==="
awk '/^struct module \{/,/^\};/' /userdisk/kbuild/linux-5.10.160/include/linux/module.h | tail -40
echo "=== KALLSYMS_MARKERS ==="
for s in klp_patch_object klp_enable_patch ftrace_callsites __jump_table trace_event_raw_event __tracepoint_ sig_ok unused_syms param_lock; do
  printf "%-24s %s\n" "$s" "$(grep -c "$s" /proc/kallsyms)"
done
echo "=== TRACEFS ==="
ls -d /sys/kernel/tracing /sys/kernel/debug/tracing 2>/dev/null || echo no-tracefs
echo "=== MODULES_NOW ==="
cat /proc/modules 2>/dev/null || echo none
echo "=== FILESYSTEMS ==="
cat /proc/filesystems
