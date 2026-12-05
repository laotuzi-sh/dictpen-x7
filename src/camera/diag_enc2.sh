#!/bin/sh
echo "== mpp_info_test =="
timeout 5 /bin/mpp_info_test 2>&1 | head -30
echo "== output size =="
ls -l /tmp/o.h264 2>/dev/null
echo "== real input test =="
dd if=/dev/zero of=/tmp/in1080.yuv bs=3110400 count=10 2>/dev/null
rm -f /tmp/o2.h264
/bin/mpi_enc_test -i /tmp/in1080.yuv -o /tmp/o2.h264 -w 1920 -h 1080 -n 10 -t 7 -f 0 >/tmp/e2.log 2>&1
echo "exit=$?"
ls -l /tmp/o2.h264 2>/dev/null
wc -c /tmp/e2.log
head -10 /tmp/e2.log
