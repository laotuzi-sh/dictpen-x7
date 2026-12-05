#!/bin/sh
echo "== ldd =="
ldd /bin/mpi_enc_test 2>&1 | head -20
echo "== libs =="
ls -l /usr/lib/librockchip_mpp* /usr/lib/libmpp* 2>/dev/null
echo "== version strings =="
strings /usr/lib/librockchip_mpp.so.0 | grep -i -e "mpp version" -e "version" | head -12
echo "== bins =="
ls /usr/bin /bin 2>/dev/null | grep -i -e mpi -e mpp -e rga -e enc_test | sort -u
echo "== try args =="
/bin/mpi_enc_test -i /dev/zero -o /tmp/o.h264 -w 1920 -h 1080 -n 2 >/tmp/e1.log 2>&1
echo "exit=$?"
wc -c /tmp/e1.log
head -20 /tmp/e1.log
echo "== mpp_service open =="
head -c 0 /dev/mpp_service && echo open_ok
