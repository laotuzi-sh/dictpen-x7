#!/bin/sh
echo "== KILL MAKE =="
pkill -f 'make.*M=' 2>/dev/null
pkill make 2>/dev/null
sleep 1
pgrep -af make | head
echo "== NR LOG =="
tail -5 /tmp/nr.log 2>/dev/null
KD=/userdisk/kbuild/linux-5.10.160
echo "== PATCH AUTOCONF =="
sed -i 's/^#define CONFIG_NR_CPUS 256$/#define CONFIG_NR_CPUS 4/' $KD/include/generated/autoconf.h
grep -n 'CONFIG_NR_CPUS' $KD/include/generated/autoconf.h
grep -n 'CONFIG_NR_CPUS' $KD/include/config/auto.conf 2>/dev/null
grep -n 'CONFIG_NR_CPUS' $KD/.config
echo "== DONE =="
