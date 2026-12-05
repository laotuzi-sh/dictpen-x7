#!/bin/sh
echo "== libs needed =="
for l in libstdc++.so.6 libgcc_s.so.1 libm.so.6 libc.so.6 librockchip_mpp.so.1; do
  for p in /lib /usr/lib /lib64 /usr/lib64; do
    [ -e "$p/$l" ] && echo "FOUND $p/$l"
  done
done
echo "== mpp test direct =="
/bin/mpi_enc_test -v
echo "rc=$?"
echo "== pipe through cat =="
/bin/mpi_enc_test -v 2>&1 | cat
echo "== mpp_info_test =="
/bin/mpp_info_test 2>&1 | cat
echo "== decoder test help =="
/bin/mpi_dec_test -h 2>&1 | head -5
echo "== dmesg mpp =="
dmesg | grep -i -e mpp -e vepu -e vdpu | tail -10
