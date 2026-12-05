#!/bin/sh
# A/B 对比：等相机空闲 -> 原厂 IQ 拍 A -> 特调 IQ 拍 B -> 恢复 3A
# 任一环节失败自动回滚到原厂 IQ，避免留下半套配置
D=/userdisk/cam
LOG=/userdisk/cam/ab_iq.log
TUNED_DIR=/userdisk/iqfiles_tuned
: > "$LOG"
echo "start $(date)" >> "$LOG"

if [ ! -f "$TUNED_DIR/gc05a2_default_default.json" ]; then
    echo "RESULT no_tuned_file"
    exit 20
fi

# 等待相机连续 20 秒空闲，最多等 180 秒
idle=0
waited=0
while [ "$idle" -lt 20 ] && [ "$waited" -lt 180 ]; do
    if pidof camera >/dev/null 2>&1; then
        idle=0
    else
        idle=$((idle + 1))
    fi
    sleep 1
    waited=$((waited + 1))
done
if [ "$idle" -lt 20 ]; then
    echo "RESULT camera_busy waited=$waited"
    exit 21
fi
echo "idle confirmed $(date)" >> "$LOG"

# 先确保原厂 IQ，并重启 3A 让它重新加载
umount /etc/iqfiles 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
sleep 1

BEFORE=$(ls -t /userdisk/photos/*.jpg 2>/dev/null | head -1)
cd "$D" || exit 1
sh camera.sh --shot >> "$LOG" 2>&1
RC1=$?
BASE=$(ls -t /userdisk/photos/*.jpg 2>/dev/null | head -1)
if [ "$BASE" = "$BEFORE" ] || [ "$RC1" -ne 0 ]; then
    echo "baseline failed rc=$RC1 before=$BEFORE base=$BASE" >> "$LOG"
    setsid /usr/bin/rkaiq_3A_server </dev/null >/dev/null 2>&1 &
    echo "RESULT baseline_failed rc=$RC1"
    exit 10
fi
echo "baseline=$BASE" >> "$LOG"

sleep 2
mount --bind "$TUNED_DIR" /etc/iqfiles || {
    echo "mount failed" >> "$LOG"
    echo "RESULT mount_failed"
    exit 11
}
killall rkaiq_3A_server 2>/dev/null
sleep 1

BEFORE2=$(ls -t /userdisk/photos/*.jpg 2>/dev/null | head -1)
sh camera.sh --shot >> "$LOG" 2>&1
RC2=$?
TUNED=$(ls -t /userdisk/photos/*.jpg 2>/dev/null | head -1)
if [ "$TUNED" = "$BEFORE2" ] || [ "$RC2" -ne 0 ]; then
    echo "tuned failed rc=$RC2 before=$BEFORE2 tuned=$TUNED" >> "$LOG"
    umount /etc/iqfiles 2>/dev/null
    setsid /usr/bin/rkaiq_3A_server </dev/null >/dev/null 2>&1 &
    echo "RESULT tuned_failed rc=$RC2"
    exit 12
fi
echo "tuned=$TUNED" >> "$LOG"

# 恢复 3A 服务，保留特调 IQ 挂载
setsid /usr/bin/rkaiq_3A_server </dev/null >/dev/null 2>&1 &
sleep 2
echo "rkaiq=$(pidof rkaiq_3A_server)" >> "$LOG"
echo "RESULT ok baseline=$BASE tuned=$TUNED"
