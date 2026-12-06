#!/bin/sh
# 导出当前开机所有 gc05a2 取流模式记录
dmesg | grep gc05a2_s_stream > /userdisk/diag/s_stream_now.log
echo DONE
