#!/bin/sh
echo "===== PROCMOUNTS ====="
grep -i iq /proc/mounts
echo "===== /userdisk/iq ====="
ls -l /userdisk/iq
echo "===== /userdisk/iqfiles_tuned ====="
ls -l /userdisk/iqfiles_tuned
echo "===== MD5 ====="
md5sum /etc/iqfiles/gc05a2_default_default.json /userdisk/iq/* 2>/dev/null
echo "===== SIZES ====="
wc -c /etc/iqfiles/gc05a2_default_default.json /userdisk/iqfiles_tuned/* 2>/dev/null
echo "===== BOOT HOOK ====="
ls -l /userdisk/boot /userdisk/skip_re 2>/dev/null | head -30
grep -rl "iqfile" /userdisk/boot /userdisk/skip_re /userdisk/diag 2>/dev/null | head
echo "===== CAMERA SH ====="
cat /userdisk/cam/camera.sh 2>/dev/null
echo "===== HB ====="
cat /userdisk/cam/camera.hb 2>/dev/null
echo; date
echo "===== DONE ====="
