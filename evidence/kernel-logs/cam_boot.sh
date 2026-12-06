#!/bin/sh
# boot.sh - 开机启动相机相关服务（相册 8080/8090 + 手势入口）
D=/userdisk/cam
mkdir -p /userdisk/photos /userdisk/videos
if ! pidof camserve >/dev/null 2>&1; then
    setsid "$D/camserve" 8080 >>"$D/camserve.log" 2>&1 &
    setsid "$D/camserve" 8090 >>"$D/camserve.log" 2>&1 &
fi
if ! pidof camwatch >/dev/null 2>&1; then
    setsid "$D/camwatch" >>"$D/camwatch.log" 2>&1 &
fi
