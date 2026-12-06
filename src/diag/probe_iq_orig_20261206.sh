#!/bin/sh
# 取证: 临时 unmount 查看 erofs 原厂 IQ, 备份后立即恢复 bind mount
DST=/etc/iqfiles/gc05a2_default_default.json
SRC=/userdisk/iq/gc05a2_default_default_720lsc.json
LOG=/userdisk/diag/iq_orig_probe.log
exec 2>&1
echo "=== BEFORE $(date) ==="
mount | grep iqfiles
md5sum $DST
ls -l $DST

echo "=== UMOUNT ==="
umount $DST
echo "umount rc=$?"
ls -l $DST 2>&1
md5sum $DST 2>&1
mkdir -p /userdisk/diag/iqorig
cp $DST /userdisk/diag/iqorig/gc05a2_orig.json 2>&1
ls -l /userdisk/diag/iqorig/gc05a2_orig.json 2>&1

echo "=== REMOUNT ==="
mount --bind $SRC $DST
echo "mount rc=$?"
mount | grep iqfiles
md5sum $DST
ls -l $DST

echo "=== TUNED BACKUP ==="
ls -l /userdisk/iqfiles_tuned/gc05a2_default_default.json
md5sum /userdisk/iqfiles_tuned/gc05a2_default_default.json

echo "=== DIAG LOGS ==="
ls -l /userdisk/diag/ | head -40
echo "--- boot.log tail ---"
tail -40 /userdisk/diag/boot.log 2>/dev/null
echo "--- iqlsc.log ---"
tail -30 /userdisk/diag/iqlsc.log 2>/dev/null
echo "--- lsc720test.log tail ---"
tail -20 /userdisk/diag/lsc720test.log 2>/dev/null
echo "--- cam last_run ---"
tail -40 /userdisk/cam/last_run.log 2>/dev/null
echo "--- watch.log ---"
tail -20 /userdisk/cam/watch.log 2>/dev/null
echo "--- health.log ---"
tail -10 /userdisk/cam/health.log 2>/dev/null
echo "=== DONE ==="
