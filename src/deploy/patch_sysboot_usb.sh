#!/bin/sh
# 修正 sysboot.sh：把 mpi 桩移到 exit 0 之前，并加入 USB 模块加载 + 自动挂载
F=/userdisk/skip_re/sysboot.sh
cp -f "$F" "$F.bak.usb"

# 删除 exit 0 之后的死代码块
sed -i '/^# 2026-12-05: 屏蔽 mpi_enc_test/,$d' "$F"

if ! grep -q 'USBSTOR_BEGIN' "$F"; then
cat > /tmp/usbblk.txt <<'EOF'
# USBSTOR_BEGIN
# 屏蔽 mpi_enc_test（rk_vcodec mpp_dev_open 空指针导致 panic 重启）
mkdir -p /userdisk/skip_re/stub
[ -x /userdisk/skip_re/stub/mpi_enc_test ] || printf '#!/bin/sh\nexit 0\n' > /userdisk/skip_re/stub/mpi_enc_test
chmod 755 /userdisk/skip_re/stub/mpi_enc_test 2>/dev/null
grep -q ' /usr/bin/mpi_enc_test ' /proc/mounts || mount --bind /userdisk/skip_re/stub/mpi_enc_test /usr/bin/mpi_enc_test 2>/dev/null
# USB 存储：加载模块并启动自动挂载守护
[ -f /userdisk/kbuild/usbmods_load.sh ] && sh /userdisk/kbuild/usbmods_load.sh
pgrep -f usbmount.sh >/dev/null 2>&1 || setsid sh /userdisk/kbuild/usbmount.sh </dev/null >/dev/null 2>&1 &
# USBSTOR_END
EOF
awk 'FNR==NR{blk=blk $0 "\n"; next} /^sh \/userdisk\/cam\/boot\.sh$/ && !d {printf "%s", blk; d=1} {print}' /tmp/usbblk.txt "$F" > /tmp/sysboot.new
cat /tmp/sysboot.new > "$F"
fi

# 立即生效
[ -f /userdisk/kbuild/usbmods_load.sh ] && sh /userdisk/kbuild/usbmods_load.sh
pgrep -f usbmount.sh >/dev/null 2>&1 || setsid sh /userdisk/kbuild/usbmount.sh </dev/null >/dev/null 2>&1 &
sleep 1
echo "PATCH_OK"
grep -n 'USBSTOR\|usbmount\|mpi_enc_test\|^exit 0' "$F"
echo "== MODS =="
awk '{printf "%s ",$1}' /proc/modules | tr -s ' ' '\n' | grep -E '^(usb_storage|sd_mod|scsi_mod|scsi_common|sg_pool|fat|vfat|exfat|nls_cp437)$' | tr '\n' ' '
echo
echo "== FS =="
grep -E 'vfat|exfat' /proc/filesystems
echo "== WATCH =="
pgrep -f usbmount.sh | tr '\n' ' '; echo
