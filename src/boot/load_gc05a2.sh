#!/bin/sh
# 开机持久化 720p60 传感器模式：用并排驱动 gc05a2_720 替换原厂 gc05a2 的绑定
# 背景：原厂 gc05a2.ko 由 /etc/init.d/S01systeminit 开机即 insmod，refcnt 被内核钉住，不能 rmmod；
#       改名模块 driver name = gc05a2_720、of_match 相同，unbind 后 insmod 会自动绑定 2-0037。
# 时序：S99 skip_login.sh 中、sysboot.sh 之前调用。此时 S01 已拉起 rkaiq_3A_server 与 CaptureFrame，
#       它们持有旧 subdev 句柄，必须先停掉，换绑后再拉起。
LOG=/userdisk/diag/boot.log
KO=/userdisk/gc05a2build/gc05a2_720_renamed.ko
DEV=2-0037
DRV=/sys/bus/i2c/drivers/gc05a2
log() { echo "$(date) gc05a2_720: $*" >> "$LOG"; }

# 0) 720p IQ 补丁：只读 rootfs 的 /etc/iqfiles 无法直接改，用 bind-mount 覆盖
#    IQ 增加了 1280x720 的 LSC resolutionAll + 15 张 720p LSC 标定表；缺它时 ALSC 报
#    "can't find 1280x720 in lscResName"，AIQ 无法下发 ISP 参数，720p 全黑。
IQ_SRC=/userdisk/iq/gc05a2_default_default_720lsc.json
IQ_DST=/etc/iqfiles/gc05a2_default_default.json
if [ -f "$IQ_SRC" ] && [ -f "$IQ_DST" ] && ! grep -q " $IQ_DST " /proc/mounts; then
    if mount --bind "$IQ_SRC" "$IQ_DST" 2>>"$LOG"; then
        log "iq 720lsc mounted"
    else
        log "iq 720lsc mount failed"
    fi
fi

[ -f "$KO" ] || { log "no ko"; exit 0; }
[ -e "/sys/bus/i2c/devices/$DEV" ] || { log "no $DEV"; exit 0; }
CUR=$(basename "$(readlink /sys/bus/i2c/devices/$DEV/driver 2>/dev/null)" 2>/dev/null)
[ "$CUR" = "gc05a2_720" ] && { log "already bound"; exit 0; }

# 1) 停 3A 与 CaptureFrame（暂停其 guardian，防止立刻重新拉起）
CF_GUARDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
for p in $CF_GUARDS; do kill -STOP "$p" 2>/dev/null; done
killall CaptureFrame 2>/dev/null
start-stop-daemon -K -p /tmp/.rkaiq_3A 2>/dev/null
killall rkaiq_3A_server 2>/dev/null
rm -f /tmp/.rkaiq_3A
sleep 1

# 2) 换绑
if [ -e "$DRV/$DEV" ]; then
    echo "$DEV" > "$DRV/unbind" 2>/dev/null || log "unbind failed"
fi
if [ -d /sys/bus/i2c/drivers/gc05a2_720 ]; then
    # 模块已加载（可能未绑定），直接绑定，rmmod 对无 exit 的模块无效
    echo "$DEV" > /sys/bus/i2c/drivers/gc05a2_720/bind 2>/dev/null || log "bind failed"
else
    insmod "$KO" 2>>"$LOG"
fi
sleep 1
NEW=$(basename "$(readlink /sys/bus/i2c/devices/$DEV/driver 2>/dev/null)" 2>/dev/null)

if [ "$NEW" = "gc05a2_720" ]; then
    log "bound ok"
    # 换绑后 sensor->csi2-dphy3 链路默认关闭，ISP(/dev/video29) 依赖该链路
    media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]' >>"$LOG" 2>&1
    for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
    setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
    log "capframe/3a restarting"
    exit 0
fi

# 3) 失败回滚：从改名驱动解绑，重新绑定原厂驱动，恢复服务
echo "$DEV" > /sys/bus/i2c/drivers/gc05a2_720/unbind 2>/dev/null
[ -e "$DRV/bind" ] && echo "$DEV" > "$DRV/bind" 2>/dev/null
for p in $CF_GUARDS; do kill -CONT "$p" 2>/dev/null; done
setsid /usr/bin/load_3A_server.sh >/dev/null 2>&1 &
log "bind failed (driver=$NEW), rolled back"
exit 1
