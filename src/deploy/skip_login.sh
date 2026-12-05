#!/bin/sh
# 开机入口（2026-11-29 合并）
#   0) 本次开机去重：input-event-daemon 也会调用本脚本，用 boot_id 保证 sysboot/keeper 每次开机只跑一次
#   1) dns-blackhole —— 尽早执行，确保 cleaner（开机约 35s）拉不到白名单
#   2) sysboot.sh —— 原 skip_login.sh 的系统引导逻辑：ADB 免密/SSH/禁用局域网 ADB/UDC/网络守护/相机 boot
#   3) keeper.sh  —— sideload 保活：数据镜像 + 开机判定
DISTRO=/userdisk/skip_re
LOG=/userdisk/diag/boot.log
mkdir -p /userdisk/diag 2>/dev/null

BOOTID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
STAMP=$DISTRO/.boot_id
if [ -n "$BOOTID" ]; then
    if [ "$(cat "$STAMP" 2>/dev/null)" = "$BOOTID" ]; then
        echo "$(date) wrapper: already ran this boot, skip" >> "$LOG" 2>/dev/null
        exit 0
    fi
    echo "$BOOTID" > "$STAMP" 2>/dev/null
fi

[ -x "$DISTRO/dns-blackhole.sh" ] && /bin/sh "$DISTRO/dns-blackhole.sh" apply >/dev/null 2>&1
echo "$(date) wrapper: dns applied" >> "$LOG" 2>/dev/null
echo "$(date) wrapper: sysboot start" >> "$LOG" 2>/dev/null
/bin/sh "$DISTRO/sysboot.sh" >> "$LOG" 2>&1

# crontab 存储是易失的（重启即丢），每次开机重装镜像任务
CT=/tmp/cron.$$
crontab -l 2>/dev/null | grep -v 'KEEPER_MODE=mirror' > "$CT"
echo '*/5 * * * * KEEPER_MODE=mirror /bin/sh /userdisk/skip_re/keeper.sh >/dev/null 2>&1' >> "$CT"
crontab "$CT" 2>/dev/null && echo "$(date) wrapper: cron installed" >> "$LOG" 2>/dev/null
rm -f "$CT"

echo "$(date) wrapper: keeper start" >> "$LOG" 2>/dev/null
exec /bin/sh "$DISTRO/keeper.sh" >> "$LOG" 2>&1
