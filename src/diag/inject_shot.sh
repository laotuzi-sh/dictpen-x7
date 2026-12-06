#!/bin/sh
# 实验: camera --shot 期间注入 0x0101=0x00, 验证 Bayer 相位/翻转是否导致偏色
# 用法: sh inject_shot.sh <sleep秒> [额外camera参数]
S=$1
shift
LOG=/userdisk/diag/inject.log
: > "$LOG"
T0=$(date +%s)
(
  sleep "$S"
  echo "inject at +${S}s ($(date +%T))" >> "$LOG"
  i2ctransfer -y -f 2 w2@0x37 0x01 0x01 0x00 >> "$LOG" 2>&1
  echo -n "readback=" >> "$LOG"
  i2ctransfer -y -f 2 w2@0x37 0x01 0x01 r1 >> "$LOG" 2>&1
) &
sh /userdisk/cam/camera.sh --shot "$@"
RC=$?
echo "shot rc=$RC done at +$(( $(date +%s) - T0 ))s" >> "$LOG"
tail -30 "$LOG"
echo === camera log photo line ===
grep -E "PHOTO|S_FMT|AF" /userdisk/cam/last_run.log | tail -12
ls -t /userdisk/photos/*.jpg | head -2
