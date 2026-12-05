#!/bin/sh
echo "=== STEXT ==="
grep -E " (_stext|_text|__init_begin|start_kernel)$" /proc/kallsyms
echo "=== BYNAME ==="
ls -l /dev/block/by-name/ 2>/dev/null | head -30
echo "=== MISC ==="
cat /proc/cmdline
echo "=== END ==="
