#!/bin/sh
# 临时插桩：打印 SCSI target 注册路径状态，定位 target device_add 是否被跳过
set -e
KD=/userdisk/kbuild/linux-5.10.160
F=$KD/drivers/scsi/scsi_sysfs.c
BAK=/userdisk/offp/scsi_sysfs.c.dbg_orig

[ -f "$BAK" ] || cp -f "$F" "$BAK"

# 从备份恢复，避免重复插桩
cp -f "$BAK" "$F"

# 1) scsi_target_add 入口打印
awk '
/^static int scsi_target_add\(struct scsi_target \*starget\)$/ { f=1 }
f==1 && /^	int error;$/ {
  print "\tpr_err(\"STGDBG target_add enter: name=%s state=%d sd=%px parent=%px p=%px\\n\", dev_name(&starget->dev), starget->state, starget->dev.kobj.sd, starget->dev.parent, starget->dev.p);"
  print
  next
}
f==1 && /^	transport_add_device\(&starget->dev\);$/ {
  print "\tpr_err(\"STGDBG target_add done: sd=%px state=%d\\n\", starget->dev.kobj.sd, starget->state);"
  print
  f=0
  next
}
{ print }
' "$F" > "$F.new" && mv -f "$F.new" "$F"

# 2) scsi_sysfs_add_sdev 入口打印 starget 指针/状态
awk '
/^int scsi_sysfs_add_sdev\(struct scsi_device \*sdev\)$/ { g=1 }
g==1 && /^	struct scsi_target \*starget = sdev->sdev_target;$/ {
  print
  print "\tpr_err(\"STGDBG add_sdev: sdev=%s starget=%px state=%d sd=%px\\n\", dev_name(&sdev->sdev_gendev), starget, starget->state, starget->dev.kobj.sd);"
  g=0
  next
}
{ print }
' "$F" > "$F.new" && mv -f "$F.new" "$F"

grep -n "STGDBG" "$F"
echo "PATCH_OK"
