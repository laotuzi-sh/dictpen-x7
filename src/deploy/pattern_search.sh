#!/bin/sh
OUT=/userdisk/diag/pattern_search.txt
IMG=/userdisk/boot/Image
{
echo "== search elv sequence f9401801 b40000e1 =="
od -A d -t x4 -v $IMG 2>/dev/null | grep -n -m 10 'f9401801 b40000e1'
echo "== search f942c800 b40000e0 =="
od -A d -t x4 -v $IMG 2>/dev/null | grep -n -m 10 'f942c800 b40000e0'
} > $OUT 2>&1
sync
cat $OUT
