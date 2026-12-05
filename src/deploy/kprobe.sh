#!/bin/sh
echo "=== BTF ==="
ls -l /sys/kernel/btf/vmlinux 2>/dev/null || echo no-btf
echo "=== KPTR ==="
cat /proc/sys/kernel/kptr_restrict 2>/dev/null
echo "=== SYMS ==="
grep -E " (_text|do_init_module|free_module|layout_sections|move_module|module_enable_ro)$" /proc/kallsyms
echo "=== MODULES_DIR ==="
ls /vendor/lib/modules 2>/dev/null | head -20
echo "=== END ==="
