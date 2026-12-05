#!/bin/sh
# 用桩程序覆盖 /usr/bin/mpi_enc_test：阻止厂商驱动空指针崩溃，并记录调用者
mkdir -p /userdisk/skip_re/stub /userdisk/diag
cat > /userdisk/skip_re/stub/mpi_enc_test <<"EOF"
#!/bin/sh
{
  date
  echo "PPID=$PPID"
  echo -n "PARENT: "; tr '\0' ' ' < /proc/$PPID/cmdline 2>/dev/null; echo
  echo "ARGS: $0 $*"
} >> /userdisk/diag/mpi_enc_test_calls.log 2>&1
exit 0
EOF
chmod 755 /userdisk/skip_re/stub/mpi_enc_test
mount --bind /userdisk/skip_re/stub/mpi_enc_test /usr/bin/mpi_enc_test 2>/dev/null && echo BIND_OK || echo BIND_FAIL
head -2 /usr/bin/mpi_enc_test
# 持久化到开机脚本（幂等）
F=/userdisk/skip_re/sysboot.sh
if [ -f "$F" ] && ! grep -q "mpi_enc_test" "$F"; then
cat >> "$F" <<"EOF"

# 2026-12-05: 屏蔽 mpi_enc_test（rk_vcodec mpp_dev_open 空指针导致 panic 重启）
mkdir -p /userdisk/skip_re/stub
[ -x /userdisk/skip_re/stub/mpi_enc_test ] || printf '#!/bin/sh\nexit 0\n' > /userdisk/skip_re/stub/mpi_enc_test
chmod 755 /userdisk/skip_re/stub/mpi_enc_test 2>/dev/null
mount --bind /userdisk/skip_re/stub/mpi_enc_test /usr/bin/mpi_enc_test 2>/dev/null
EOF
echo PERSIST_OK
else
echo PERSIST_SKIP
fi
