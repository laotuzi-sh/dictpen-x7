#!/bin/sh
# camera.sh - 接管屏幕运行相机页, 退出后恢复主界面
# 用法: sh /userdisk/cam/camera.sh [--shot|--rec N|--maxsec N|--imgrot N]
# 策略: 进入时暂停(SIGSTOP)守护进程, 退出时恢复(SIGCONT), 不杀死重建, 避免重复实例
DIR=/userdisk/cam
LOG=/userdisk/cam/last_run.log
LOCK=/userdisk/cam/camera.lock

# 防止并发启动 (例如恢复主界面的窗口内再次触发)
if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK" 2>/dev/null)" 2>/dev/null; then
    echo "camera already running (pid $(cat "$LOCK"))"
    exit 3
fi
echo $$ > "$LOCK"

DP_PIDS=""
CF_PIDS=""
IE_PIDS=""

resume_guardians() {
    for p in $DP_PIDS; do kill -CONT "$p" 2>/dev/null; done
    for p in $CF_PIDS; do kill -CONT "$p" 2>/dev/null; done
    for p in $IE_PIDS; do kill -CONT "$p" 2>/dev/null; done
    DP_PIDS=""
    CF_PIDS=""
    IE_PIDS=""
}

cleanup() {
    resume_guardians
    rm -f "$LOCK"
}
trap 'cleanup' EXIT INT TERM

HAD_RKAIQ=0
if pidof rkaiq_3A_server >/dev/null 2>&1; then HAD_RKAIQ=1; fi

# 0. 息屏时拒绝启动: 强制点亮会绕过触摸驱动的 resume, 导致下次息屏卡死
DPMS=$(cat /sys/class/drm/card0-DSI-1/dpms 2>/dev/null)
if [ "$DPMS" = "Off" ]; then
    echo "screen off (dpms=Off), wake with power key first"
    exit 2
fi
MAX=$(cat /sys/class/backlight/backlight/max_brightness 2>/dev/null)
[ -n "$MAX" ] && echo "$MAX" > /sys/class/backlight/backlight/brightness 2>/dev/null

# 1. 暂停守护进程 (不杀, 防止系统重新拉起产生重复实例)
DP_PIDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runDictPen")
CF_PIDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/runCapFrame")
IE_PIDS=$(pgrep -f "/usr/bin/guardian_run /usr/bin/run_input_event_monitor")
for p in $DP_PIDS; do kill -STOP "$p" 2>/dev/null; done
for p in $CF_PIDS; do kill -STOP "$p" 2>/dev/null; done
for p in $IE_PIDS; do kill -STOP "$p" 2>/dev/null; done
# 停掉空闲管理器: 否则 60 秒无触摸会 freq_adj low + 关屏, 导致预览降到 0.3fps 甚至重启
for p in $(pidof input-event-daemon); do kill -9 "$p" 2>/dev/null; done
# 恢复性能模式: 上一次 low 状态会残留
/usr/bin/freq_adj high 2>/dev/null
sleep 0.3

# 2. 停子进程 (守护已暂停, 不会拉起)
kill_children() {
    for p in $(pidof miniapp); do kill -9 "$p" 2>/dev/null; done
    for p in $(pidof CaptureFrame); do kill -9 "$p" 2>/dev/null; done
}
kill_guardians() {
    for p in $(pgrep -f "$1"); do kill -9 "$p" 2>/dev/null; done
}
i=0
while [ $i -lt 6 ]; do
    kill_children
    sleep 0.3
    if [ -z "$(pidof miniapp)" ] && [ -z "$(pidof CaptureFrame)" ]; then break; fi
    i=$((i + 1))
done
echo "guardians stopped dp=[$DP_PIDS] cf=[$CF_PIDS] children miniapp=$(pidof miniapp) capframe=$(pidof CaptureFrame) tries=$i"

mkdir -p /userdisk/photos /userdisk/videos

# 3. 3A 服务
if [ "$HAD_RKAIQ" = "0" ]; then
    setsid /usr/bin/rkaiq_3A_server >/dev/null 2>&1 &
    sleep 1.2
fi

# 4. 运行相机 (退出时保持显示 8 秒, 交给主界面接管, 避免触摸驱动挂起)
HB=/userdisk/cam/camera.hb
KFLAG=/tmp/camera_wd_killed
rm -f "$KFLAG"
date +%s > "$HB" 2>/dev/null
WD=0
case " $* " in
    *" --shot "*|*" --rawdng "*|*" --selftest "*) WD=0 ;;
    *) WD=1 ;;
esac
# 调用方已指定 --keepdisplay 时不再追加默认值, 避免覆盖 0/300
KEEP_ARG="--keepdisplay 8"
case "$*" in
    *--keepdisplay*) KEEP_ARG="" ;;
esac
run_camera() {
    "$DIR/camera" $KEEP_ARG "$@" > "$LOG" 2>&1 &
    CPID=$!
    (
        while kill -0 "$CPID" 2>/dev/null; do
            sleep 2
            now=$(date +%s)
            hb=$(cat "$HB" 2>/dev/null)
            [ -z "$hb" ] && hb=0
            if [ $((now - hb)) -gt 8 ]; then
                echo "$(date '+%F %T') watchdog: heartbeat stale $((now - hb))s, kill $CPID" >> /userdisk/cam/watch.log
                touch "$KFLAG"
                kill -9 "$CPID" 2>/dev/null
                break
            fi
        done
    ) &
    WPID=$!
    wait "$CPID"
    RC=$?
    kill "$WPID" 2>/dev/null
    wait "$WPID" 2>/dev/null
}
if [ "$WD" = "1" ]; then
    run_camera "$@"
    # 卡死被杀后自动重启一次, 仍失败则交给上层
    if [ -f "$KFLAG" ] && [ "$RC" -ne 0 ]; then
        echo "$(date '+%F %T') watchdog: restart camera once" >> /userdisk/cam/watch.log
        rm -f "$KFLAG"
        sleep 1
        date +%s > "$HB"
        run_camera "$@"
    fi
else
    "$DIR/camera" $KEEP_ARG "$@" > "$LOG" 2>&1
    RC=$?
fi
echo "camera rc=$RC (log: $LOG)"

# 4b. 异常退出时收尾未封装的 .h264 (看门狗 kill -9 会留下裸流)
H=$(ls -t /userdisk/videos/*.h264 2>/dev/null | head -1)
if [ -n "$H" ]; then
    MP="${H%.h264}.mp4"
    if [ ! -s "$MP" ]; then
        FR=30
        [ -s "$H.fps" ] && FR=$(cat "$H.fps")
        /usr/bin/ffmpeg -y -loglevel error -framerate "$FR" -f h264 -i "$H" \
            -c copy -movflags +faststart "$MP" >> /userdisk/cam/watch.log 2>&1
        if [ -s "$MP" ]; then
            echo "$(date '+%F %T') remux ok $MP fps=$FR" >> /userdisk/cam/watch.log
            rm -f "$H" "$H.fps"
        else
            echo "$(date '+%F %T') remux failed $H fps=$FR" >> /userdisk/cam/watch.log
        fi
    fi
fi

# 4c. 拍照后健康检查: fps<20 说明仍处在降频/异常状态, 恢复正常频率
if [ "$WD" = "0" ] && [ "$RC" -eq 0 ]; then
    HF=$(grep -o 'HEALTH fps=[0-9.]*' "$LOG" 2>/dev/null | tail -1 | cut -d= -f2)
    if [ -n "$HF" ]; then
        echo "$(date '+%F %T') health fps=$HF" >> /userdisk/cam/health.log
        LOW=$(awk -v f="$HF" 'BEGIN{print (f < 20) ? 1 : 0}')
        if [ "$LOW" = "1" ]; then
            echo "$(date '+%F %T') health fps=$HF low, freq_adj high" >> /userdisk/cam/watch.log
            /usr/bin/freq_adj high 2>/dev/null
        fi
    fi
fi

# 5. 收尾
if [ "$HAD_RKAIQ" = "0" ]; then
    killall rkaiq_3A_server 2>/dev/null
    sleep 0.2
fi

# 6. 恢复守护进程; 若 2 秒内没有拉起子进程, 兜底重启对应守护
resume_guardians
sleep 2
if [ -z "$(pidof miniapp)" ]; then
    echo "guardian did not restart miniapp, fallback"
    kill_guardians "/usr/bin/guardian_run /usr/bin/runDictPen"
    setsid /usr/bin/guardian_run /usr/bin/runDictPen >/dev/null 2>&1 &
fi
if [ -z "$(pidof CaptureFrame)" ]; then
    echo "guardian did not restart CaptureFrame, fallback"
    kill_guardians "/usr/bin/guardian_run /usr/bin/runCapFrame"
    setsid /usr/bin/guardian_run /usr/bin/runCapFrame >/dev/null 2>&1 &
fi
# 空闲管理器在相机期间被杀死, 此处兜底拉起, 否则息屏/降频策略失效
if [ -z "$(pidof input-event-daemon)" ]; then
    echo "input-event-daemon missing, restart"
    setsid /usr/bin/input-event-daemon -v >/dev/null 2>&1 &
fi
sleep 1
echo "miniapp=$(pidof miniapp) capframe=$(pidof CaptureFrame) guardians=$(pgrep -f guardian_run | tr '\n' ' ')"
echo done
