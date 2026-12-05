#!/bin/sh
OUT=/userdisk/diag/find_headers.txt
{
echo "== /lib/modules content =="
ls -la /lib/modules/ 2>/dev/null | head -60
echo "== possible build symlinks =="
find /lib/modules /usr/src /usr/lib/modules -maxdepth 3 -name 'build' -o -maxdepth 3 -name 'autoconf.h' -o -maxdepth 3 -name 'auto.conf' 2>/dev/null
echo "== search autoconf.h/auto.conf outside our tree =="
find / -name 'autoconf.h' -not -path '/userdisk/kbuild/*' -not -path '/userdisk/alpine/*' 2>/dev/null | head -10
find / -name 'auto.conf' -not -path '/userdisk/kbuild/*' -not -path '/userdisk/alpine/*' 2>/dev/null | head -10
echo "== other .config files =="
find / -maxdepth 4 -name '.config' -not -path '/userdisk/kbuild/*' -not -path '/userdisk/alpine/*' 2>/dev/null | head -10
echo "== usr/src =="
ls -la /usr/src 2>/dev/null
echo "== vermagic of vendor module =="
strings /lib/modules/bes2600.ko 2>/dev/null | grep -E '^5\.10|vermagic' | head -5
echo "== modinfo =="
modinfo /lib/modules/bes2600.ko 2>/dev/null | head -10
} > $OUT 2>&1
sync
cat $OUT
