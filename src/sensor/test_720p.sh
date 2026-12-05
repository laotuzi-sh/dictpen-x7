#!/bin/sh
# 720p60 真实验证：等待相机空闲 -> 切到 gc05a2_720 驱动 -> 枚举 -> 取流测帧率
echo "=== wait for camera idle ==="
i=0
while [ $i -lt 400 ]; do
    if ! pidof camera >/dev/null 2>&1; then
        sleep 2
        if ! pidof camera >/dev/null 2>&1; then break; fi
    fi
    sleep 2
    i=$((i+2))
done
if pidof camera >/dev/null 2>&1; then
    echo "CAMERA_STILL_RUNNING"; ps -o pid,args | grep camera | grep -v grep; exit 9
fi
echo "WINDOW_OK uptime=$(cat /proc/uptime)"

echo "=== unbind original, load 720 module ==="
echo 2-0037 > /sys/bus/i2c/drivers/gc05a2/unbind 2>/dev/null
sleep 1
insmod /userdisk/gc05a2build/gc05a2_720_renamed.ko
echo "insmod rc=$?"
sleep 2
readlink /sys/bus/i2c/devices/2-0037/driver

echo "=== find subdev ==="
media-ctl -p -d /dev/media1 2>/dev/null | grep -A 3 "m01_b_gc05a2" | grep "device node" | head -n 1
SD=$(media-ctl -p -d /dev/media1 2>/dev/null | grep -A 3 "m01_b_gc05a2" | grep -o "/dev/v4l-subdev[0-9]*" | head -n 1)
echo "SD=$SD"
[ -n "$SD" ] || { echo "NO_SUBDEV"; exit 8; }

echo "=== enum ==="
v4l2-ctl -d "$SD" --list-subdev-framesizes pad=0,code=0x300a 2>&1
v4l2-ctl -d "$SD" --list-subdev-frameintervals pad=0,width=1280,height=720,code=0x300a 2>&1

echo "=== pipeline 1280x720 ==="
media-ctl -d /dev/media1 --set-v4l2 '"m01_b_gc05a2 2-0037":0[fmt:SGRBG10_1X10/1280x720]' 2>&1
media-ctl -d /dev/media1 --link '"m01_b_gc05a2 2-0037":0 -> "rockchip-csi2-dphy3":0[1]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-csi2-dphy3":0[fmt:SGRBG10_1X10/1280x720]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":0[fmt:SGRBG10_1X10/1280x720]' 2>&1
media-ctl -d /dev/media1 --set-v4l2 '"rockchip-mipi-csi2":1[fmt:SGRBG10_1X10/1280x720]' 2>&1
v4l2-ctl -d /dev/video11 --set-fmt-video=width=1280,height=720,pixelformat=BA10 2>&1

echo "=== stream 240 frames ==="
T0=$(cut -d' ' -f1 /proc/uptime)
timeout 25 v4l2-ctl -d /dev/video11 --stream-mmap=4 --stream-count=240 --stream-to=/dev/null 2>&1
echo "stream rc=$?"
T1=$(cut -d' ' -f1 /proc/uptime)
awk -v a=$T0 -v b=$T1 'BEGIN{d=b-a; if(d<=0)d=0.001; printf "RESULT elapsed=%.2fs fps=%.2f\n", d, 240/d}'

echo "=== dmesg evidence ==="
dmesg | grep -E "gc05a2_720" | tail -n 25
echo TEST720_DONE
