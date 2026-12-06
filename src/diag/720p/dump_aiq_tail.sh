#!/bin/sh
# 导出最近 800 行 syslog 中 AIQ 相关记录，观察初始化就绪信号与耗时
tail -n 800 /userdata/syslog/messages | grep -E "rkaiq_3A|wait stream|aiq|AIQ|sensor|mode" > /userdisk/diag/aiq_tail.log
wc -l /userdisk/diag/aiq_tail.log
