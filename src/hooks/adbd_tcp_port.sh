#!/bin/sh
# 安全修复：让 adbd 的 TCP 监听端口与 sshd 冲突（2222），从而只保留 USB ADB。
# 由 skip_login 开机钩子 bind-mount 到 /etc/profile.d/adbd_tcp_port.sh（EROFS 不可改）。
export ADB_TCP_PORT=2222
