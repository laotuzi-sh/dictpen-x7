#!/bin/sh
echo "=== FEATURE SYMBOLS ==="
for s in tracepoint_probe_register srcu_module_notify jump_label_update jump_label_module_notify module_bug_finalize module_bug_cleanup module_kallsyms_free module_kallsyms_lookup_name module_alloc_percpu pcpu_modalloc __tracepoint_module_load module_verify_sig mod_verify_sig klp_enable_patch trace_event_reg; do
  L=$(grep -m1 -E " [a-zA-Z] $s\$" /proc/kallsyms)
  if [ -n "$L" ]; then echo "YES $s  $L"; else echo "NO  $s"; fi
done
echo "=== STATIC CALL / KALLSYMS_ALL HINTS ==="
grep -c -E " (__jump_table|__tracepoints|__tracepoints_ptrs|__kcrctab|__ksymtab)_?" /proc/kallsyms
echo "=== END ==="
