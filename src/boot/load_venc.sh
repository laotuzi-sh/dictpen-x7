#!/bin/sh
# 阶段2：开机加载含 RKVENC2 的 MPP 模块（自建，ABI 与原厂一致）
# 依赖：DTB 已含 rkvenc@ff360000 + iommu@ff36f000（boot_b 槽位）
LOG=/userdisk/diag/boot.log
KO=/userdisk/gc05a2build/rk_vcodec_dictpen.ko
[ -f "$KO" ] || exit 0
[ -d /proc/device-tree/rkvenc@ff360000 ] || { echo "$(date) venc: no dt node" >> "$LOG"; exit 0; }
if [ -e /sys/bus/platform/drivers/mpp_rkvenc2/ff360000.rkvenc ]; then
    echo "$(date) venc: already bound" >> "$LOG"
    exit 0
fi
if lsmod | grep -q rk_vcodec; then
    rmmod rk_vcodec 2>/dev/null || { echo "$(date) venc: rmmod busy" >> "$LOG"; exit 0; }
fi
if insmod "$KO"; then
    if [ -e /sys/bus/platform/drivers/mpp_rkvenc2/ff360000.rkvenc ]; then
        echo "$(date) venc: loaded and bound" >> "$LOG"
    else
        echo "$(date) venc: loaded but not bound" >> "$LOG"
    fi
else
    insmod /system/lib/modules/rk_vcodec.ko 2>/dev/null
    echo "$(date) venc: insmod failed, rolled back" >> "$LOG"
    exit 1
fi
