# -*- coding: utf-8 -*-
# 生成《有道词典笔X7 Root与相机实操手册》docx
from docx import Document
from docx.shared import Pt, RGBColor, Cm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
import os

RIG = r'c:\Users\33132\Downloads\temp_20261113_01\rig'
OUT_DIR = r'<PROJECTS_ROOT>\词典笔X7'
os.makedirs(OUT_DIR, exist_ok=True)

doc = Document()
style = doc.styles['Normal']
style.font.name = 'Microsoft YaHei'
style.font.size = Pt(10.5)
style._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
for section in doc.sections:
    section.top_margin = Cm(2.0); section.bottom_margin = Cm(2.0)
    section.left_margin = Cm(2.2); section.right_margin = Cm(2.2)


def h(text, level=1):
    p = doc.add_heading(text, level=level)
    for r in p.runs:
        r.font.name = 'Microsoft YaHei'
        r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
        r.font.color.rgb = RGBColor(0x1F, 0x2A, 0x36)


def para(text, bold=False, size=10.5, color=None, italic=False):
    p = doc.add_paragraph()
    r = p.add_run(text)
    r.bold = bold; r.italic = italic; r.font.size = Pt(size)
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if color: r.font.color.rgb = color
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.line_spacing = 1.3


def bullet(text, color=None):
    p = doc.add_paragraph(style='List Bullet')
    p.paragraph_format.left_indent = Cm(0.6)
    r = p.add_run(text)
    if color: r.font.color.rgb = color
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    r.font.size = Pt(10.5)
    p.paragraph_format.space_after = Pt(2)


def code(text):
    for line in text.strip('\n').split('\n'):
        p = doc.add_paragraph()
        r = p.add_run(line if line else ' ')
        r.font.name = 'Consolas'
        r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Consolas')
        r.font.size = Pt(8.5)
        p.paragraph_format.left_indent = Cm(0.4)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = 1.15
        pPr = p._p.get_or_add_pPr()
        pPr.append(pPr.makeelement(qn('w:shd'), {qn('w:fill'): 'F3F4F6'}))
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def table(headers, rows, widths=None):
    t = doc.add_table(rows=1, cols=len(headers))
    t.style = 'Table Grid'
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, htext in enumerate(headers):
        cell = t.rows[0].cells[i]; cell.text = ''
        r = cell.paragraphs[0].add_run(htext); r.bold = True; r.font.size = Pt(9)
        r.font.name = 'Microsoft YaHei'; r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    for row in rows:
        cells = t.add_row().cells
        for i, val in enumerate(row):
            cells[i].text = ''
            r = cells[i].paragraphs[0].add_run(str(val)); r.font.size = Pt(8.5)
            r.font.name = 'Microsoft YaHei'; r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if widths:
        for row in t.rows:
            for i, w in enumerate(widths):
                row.cells[i].width = Cm(w)
    doc.add_paragraph()


# ============ 封面 ============
p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('有道词典笔 X7\nRoot 与相机实操手册')
r.bold = True; r.font.size = Pt(24)
r.font.name = 'Microsoft YaHei'; r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
p.paragraph_format.space_before = Pt(140); p.paragraph_format.space_after = Pt(16)
p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('适用：YDPX7-1（RK3562 / Buildroot / aarch64）\n本文所有命令均在 Windows 电脑上执行，可直接复制\n版本 2026-11-22')
r.font.size = Pt(11); r.font.color.rgb = RGBColor(0x6B, 0x74, 0x80)
r.font.name = 'Microsoft YaHei'; r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
doc.add_page_break()

# ============ 0 前置 ============
h('〇、准备工作', 1)
table(['项目', '要求', '检查命令（PowerShell）'], [
    ['操作系统', 'Windows 10/11', '—'],
    ['OpenSSH 客户端', '系统自带，若无可在"可选功能"安装', 'ssh -V'],
    ['ADB（可选）', 'Google platform-tools', 'adb version'],
    ['USB 数据线', '必须支持数据传输', '插上后 adb devices 有输出'],
    ['同一局域网', '电脑与词典笔同网段', 'ping <DEVICE_IP>'],
], widths=[3.0, 6.4, 6.6])
para('本文以设备 IP <DEVICE_IP> 为例。设备 DHCP 地址可能变化，可在笔上"设置→WLAN"查看，或在路由器里找名为 YoudaoPen 的设备。')
para('重要提醒：本文所有操作基于 root 权限，会修改 /userdata 与 /userdisk（用户数据区），不影响只读系统分区与保修固件，但请先阅读第六章风险说明。', bold=True, color=RGBColor(0xB9, 0x1C, 0x1C))

# ============ 1 日常连接 ============
h('一、日常连接（设备已 root 时）', 1)
h('1.1 SSH 登录（推荐）', 2)
para('设备上的 sshd 由开机钩子自动拉起，监听 2222 和 2223，仅允许密钥登录。前提：你手上有私钥文件（本项目为 id_ed25519，原存放于 C:\\Users\\<用户名>\\.ydpen\\id_ed25519）。')
code('# 登录（首次连接输入 yes 确认指纹）\nssh -p 2222 -i C:\\Users\\33132\\.ydpen\\id_ed25519 -o StrictHostKeyChecking=no root@<DEVICE_IP>\n\n# 登录后验证身份，应输出 uid=0(root)\nid')
para('传文件：')
code('# 拉取设备文件到电脑\nscp -P 2222 -i <私钥路径> root@<DEVICE_IP>:/userdisk/photos/IMG_*.jpg D:\\照片\\ \n# 推送文件到设备\nscp -P 2222 -i <私钥路径> 本地文件 root@<DEVICE_IP>:/userdisk/')
h('1.2 USB ADB 登录', 2)
code('adb devices          # 应出现 <DEVICE_SERIAL>\nadb shell\nid                   # uid=0(root)')
para('ADB 连不上的常见原因：', bold=True)
bullet('360 手机助手常驻服务（360MobileSrv.exe）占用本机 5037 端口并导致版本冲突——退出该服务，或使用任意版本兼容的 adb。')
bullet('设备 USB 被切成了 UVC 摄像头模式（枚举只有 HD Camera、没有 ADB 接口）——重启词典笔通常恢复；详见 6.2。')
bullet('设备授权标记丢失——钩子脚本每次开机自动重建 /tmp/.adb_auth_verified，一般无需干预。')

# ============ 2 从零重建 root ============
h('二、从零重建 root 持久化', 1)
para('适用场景：设备恢复出厂、/userdata 被清空、或拿到第二台同型号设备。前提：能通过 USB ADB 进入 shell（本型号 adbd 以 root 运行且免授权标记可自建）。')
para('诚实说明：最初提权利用的是厂商 OTA 通道（AB Update 客户端拉取伪造升级包，包内脚本以 root 执行）。该一次性利用所需的本地工件（伪造元数据与推送脚本）已被清理，本章不再复述利用细节；下面的"持久化重建"步骤在拿到 ADB shell 后全部可照做。', italic=True, size=9.5)

h('2.1 建立 SSH 服务目录', 2)
code('# 进入 ADB shell 后执行：\nmkdir -p /userdisk/ssh /userdisk/skip_re /run/sshd\n\n# 生成主机密钥\nssh-keygen -t ed25519 -f /userdisk/ssh/ssh_host_ed25519_key -N "" -q\n\n# 写入 sshd 配置\ncat > /userdisk/ssh/sshd_config <<EOF\nPort 2222\nPort 2223\nListenAddress 0.0.0.0\nHostKey /userdisk/ssh/ssh_host_ed25519_key\nPidFile /tmp/sshd.pid\nAuthorizedKeysFile /userdisk/ssh/authorized_keys\nPermitRootLogin yes\nPubkeyAuthentication yes\nPasswordAuthentication no\nPermitEmptyPasswords no\nSubsystem sftp internal-sftp\nLogLevel INFO\nEOF')
h('2.2 在电脑上生成密钥对并安装公钥', 2)
code('# 电脑上执行（PowerShell）\nssh-keygen -t ed25519 -f $env:USERPROFILE\\.ydpen\\id_ed25519 -N ""\n\n# 公钥内容（一行）通过 adb 写入设备\nadb shell "mkdir -p /userdisk/ssh"\nGet-Content $env:USERPROFILE\\.ydpen\\id_ed25519.pub | adb shell "cat >> /userdisk/ssh/authorized_keys"\nadb shell "chmod 600 /userdisk/ssh/authorized_keys"')
h('2.3 写入开机钩子脚本', 2)
para('把附录 A 的 skip_login.sh 完整内容写入 /userdisk/skip_re/skip_login.sh 并赋执行权限。最稳妥的方式是先 scp 上去：')
code('# 电脑上执行\nscp -o StrictHostKeyChecking=no skip_login.sh root@<DEVICE_IP>:/userdisk/skip_re/\n# 或设备还没有 SSH 时：\nadb push skip_login.sh /userdisk/skip_re/\n# 设备上：\nchmod 755 /userdisk/skip_re/skip_login.sh\nsed -i "s/\\r$//" /userdisk/skip_re/skip_login.sh   # 去掉 Windows 换行符，必须！')
para('注意：脚本必须是 LF 换行。用 Windows 记事本编辑后直接 push 会因 CRLF 导致 sh 报 "not found" 而不执行，这是本项目实际踩过的坑。', color=RGBColor(0xB9, 0x1C, 0x1C))
h('2.4 挂接厂商守护并锁定', 2)
para('厂商的 input-event-daemon 会周期读取 /userdata/cfg/input-event-daemon.conf 中形如 “Ns = 命令” 的行并以 root 执行。追加一行并加不可变属性：')
code('# 设备上执行\ngrep -q skip_login /userdata/cfg/input-event-daemon.conf || \\\n  echo "10s = sh /userdisk/skip_re/skip_login.sh" >> /userdata/cfg/input-event-daemon.conf\n\nchattr +i /userdata/cfg/input-event-daemon.conf\n\n# 验证：应输出带 i 标志\ngrep -n skip_login /userdata/cfg/input-event-daemon.conf\nlsattr /userdata/cfg/input-event-daemon.conf')
h('2.5 立即生效与验证', 2)
code('# 手动执行一次钩子（不必等重启）\nsh /userdisk/skip_re/skip_login.sh\n\n# 电脑上验证 SSH\nssh -p 2222 -i $env:USERPROFILE\\.ydpen\\id_ed25519 root@<DEVICE_IP> id\n# 预期: uid=0(root) gid=0(root) groups=0(root),10(wheel)\n\n# 重启后再次验证（钩子应自动拉起 sshd）\nadb reboot   # 或长按电源键\n# 约 60 秒后\nssh -p 2222 -i $env:USERPROFILE\\.ydpen\\id_ed25519 root@<DEVICE_IP> "tail -2 /userdisk/diag/boot.log"')
para('回滚方法见 6.4。')

# ============ 3 相机 ============
h('三、相机功能实操', 1)
h('3.1 相机系统构成（已实测）', 2)
table(['组件', '路径', '作用'], [
    ['camwatch', '/userdisk/cam/camwatch', '静态 aarch64 守护进程，监听触摸/按键，触发进入相机'],
    ['camera.sh', '/userdisk/cam/camera.sh', '接管/恢复流程编排（暂停厂商守护→跑相机→恢复）'],
    ['camera', '/userdisk/cam/camera', '相机主程序：预览+拍照+录像，输出到 /userdisk/photos'],
    ['snap5m', '/userdisk/cam/snap5m', '5MP RAW10 单帧抓取工具（2592×1944）'],
    ['camserve', '/userdisk/cam/camserve', '网页相册（查看/下载/删除），8080 与 8090 端口'],
    ['boot.sh', '/userdisk/cam/boot.sh', '开机拉起 camserve×2 与 camwatch'],
], widths=[2.6, 4.6, 8.8])
h('3.2 在笔上直接拍照（最简单）', 2)
bullet('进入相机：连按 3 下 Home 键；或手指按住屏幕右上角区域（x 400–480、y 0–80）约 1.5 秒。')
bullet('屏幕出现取景画面后：按快门键区拍照，照片自动存到 /userdisk/photos/IMG_日期_时间.jpg。')
bullet('退出：点返回/等待自动退出，主界面（miniapp）自动恢复，无需任何手工操作。')
bullet('息屏状态下触发会被拒绝（脚本检测到 dpms=Off 直接退出，防止触摸驱动挂起）——先按电源键亮屏。')
h('3.3 从电脑远程触发', 2)
code('# 拍一张\nssh -p 2222 -i <私钥> root@<DEVICE_IP> "sh /userdisk/cam/camera.sh --shot"\n\n# 录 5 秒视频\nssh -p 2222 -i <私钥> root@<DEVICE_IP> "sh /userdisk/cam/camera.sh --rec 5"\n\n# 限时模式运行 10 秒后自动退出\nssh -p 2222 -i <私钥> root@<DEVICE_IP> "sh /userdisk/cam/camera.sh --maxsec 10"\n\n# 查看运行日志\nssh -p 2222 -i <私钥> root@<DEVICE_IP> "cat /userdisk/cam/last_run.log"')
para('camera.sh 的完整行为（读脚本所得）：SIGSTOP 暂停 runDictPen / runCapFrame 两个守护 → 杀掉 miniapp 与 CaptureFrame → 必要时拉起 rkaiq_3A_server → 运行 camera（预览 640×480 NV12，旋转 270° 适配竖屏 480×960）→ 退出后 SIGCONT 恢复守护，2 秒内未拉起则兜底重启守护。整个过程约 3–8 秒，期间笔的主界面短暂不可用属正常现象。')
h('3.4 取回照片', 2)
code('# 方式一：网页相册（推荐，可看可删）\n浏览器打开  http://<DEVICE_IP>:8090/\n\n# 方式二：scp 批量拉取\nscp -P 2222 -i <私钥> "root@<DEVICE_IP>:/userdisk/photos/IMG_*.jpg" D:\\照片\\')
h('3.5 5MP RAW 抓帧（高级，有崩溃风险）', 2)
para('gc05a2 传感器（I2C 2-0037）支持 2592×1944 RAW10。设备自带 snap5m 工具，用法：')
code('ssh -p 2222 -i <私钥> root@<DEVICE_IP> "/userdisk/cam/snap5m /userdisk/photos/raw_test.bin"\n# 帧大小应为 6,469,632 字节（2592×1944，stride 3328，BA10 打包）')
bullet('警告一：必须先停掉 CaptureFrame 与 rkaiq_3A_server，否则设备节点返回 EBUSY。', color=RGBColor(0xB9, 0x1C, 0x1C))
bullet('警告二：本项目曾用 v4l2-ctl 直接抓 /dev/video11，触发过 rkcif 驱动空指针内核崩溃（pstore 有记录）并导致设备重启。snap5m 是针对该问题修正参数后的版本，但仍建议先备份现场再测试。', color=RGBColor(0xB9, 0x1C, 0x1C))
h('3.6 网页相册服务', 2)
table(['路由', '方法', '作用'], [
    ['/', 'GET', '相册首页（照片+视频网格，每张卡片带"删"按钮）'],
    ['/t/<文件名>', 'GET', '320px 缩略图（首次访问用 ffmpeg 生成并缓存到 /userdisk/cam/thumbs）'],
    ['/view?f=<文件名>', 'GET', '大图页（下载原图 / 删除照片 / 返回）'],
    ['/p/<文件名>', 'GET', '原图内联'],
    ['/d/<文件名>', 'GET', '下载（attachment）'],
    ['/v/<文件名>', 'GET', '视频播放（支持 Range，可拖进度）'],
    ['/del', 'POST', '删除（f=文件名，t=p|v；同时删原图与缩略图，无回收站）'],
], widths=[3.6, 1.6, 10.8])
para('服务管理：')
code('# 重启相册服务\nssh -p 2222 -i <私钥> root@<DEVICE_IP> "for p in \\$(pidof camserve); do kill -9 \\$p; done; setsid /userdisk/cam/camserve 8080 </dev/null >>/userdisk/cam/camserve.log 2>&1 & setsid /userdisk/cam/camserve 8090 </dev/null >>/userdisk/cam/camserve.log 2>&1 &"\n\n# 回滚到最初自带的 Go 版相机服务\ncp -f /userdisk/cam/camserve.bak /userdisk/cam/camserve  # 然后执行上面的重启命令')
para('相册源码在设备 /userdisk/cam/album.c（C 语言，zig 交叉编译为静态二进制），文件名做了白名单校验，无法通过 URL 删除或读取 photos/videos 目录之外的文件。')

# ============ 4 文件地图 ============
h('四、设备文件地图', 1)
table(['路径', '内容'], [
    ['/userdisk/photos/', '相机照片（JPG，主相机 640×480 插值 / RAW 工具 2592×1944）'],
    ['/userdisk/videos/', '相机录像（MP4）'],
    ['/userdisk/cam/', '相机全套：camera.sh、camera、camwatch、camserve、album.c、boot.sh、日志、缩略图缓存'],
    ['/userdisk/skip_re/skip_login.sh', 'root 持久化钩子脚本'],
    ['/userdisk/ssh/', 'sshd_config、主机密钥、authorized_keys'],
    ['/userdisk/net/', 'netopt.sh（TCP/Wi-Fi 优化）、netwatch.sh（换网自动重跑）'],
    ['/userdisk/diag/', 'mon.csv 网络/功耗采样、boot.log 钩子执行记录'],
    ['/userdata/cfg/input-event-daemon.conf', '厂商按键守护配置（root 钩子挂接点，已 chattr +i）'],
    ['/userdata/applog/', '厂商应用日志（miniapp、ota.log 等）'],
], widths=[6.2, 9.8])

# ============ 5 验证清单 ============
h('五、部署后验证清单', 1)
table(['#', '检查项', '命令', '预期'], [
    ['1', 'root 身份', 'ssh ... id', 'uid=0(root)'],
    ['2', '钩子已挂接', 'grep -n skip_login /userdata/cfg/input-event-daemon.conf', '存在 "10s = sh ..." 行'],
    ['3', '配置已锁定', 'lsattr /userdata/cfg/input-event-daemon.conf', '含 ----i----'],
    ['4', '钩子在跑', 'tail -1 /userdisk/diag/boot.log', '近期时间戳 + skip_login hook'],
    ['5', 'sshd 监听', 'netstat -tlnp | grep 2222', 'sshd 进程'],
    ['6', '相机守护在跑', 'pidof camwatch', '返回 PID'],
    ['7', '相册可访问', 'curl -s -o NUL -w "%{http_code}" http://<DEVICE_IP>:8090/', '200'],
    ['8', '重启自愈', 'reboot 后 60 秒重复 1/4/5/6/7', '全部通过'],
], widths=[0.8, 3.0, 8.2, 4.0])

# ============ 6 风险与故障 ============
h('六、风险说明与故障排查', 1)
h('6.1 设备周期性重启', 2)
para('已确认机制：/usr/bin/runDictPen 内置崩溃保护——miniapp 在 15 秒内连续崩溃超过 5 次，脚本执行 update_engine --misc=clear 并 reboot。相机接管流程故意用 SIGSTOP/SIGCONT 而不是杀死守护，就是为了避开这条路径。若遇到无规律重启：先看 /userdisk/diag/boot.log 与 /userdata/applog/DictPen_*.log 定位崩溃源；pstore（/sys/fs/pstore/）里有内核 panic 记录时优先分析它。')
h('6.2 USB 只枚举出摄像头、没有 ADB', 2)
para('相机/USB gadget 实验可能把 USB 配置切到 UVC（设备管理器只看到 HD Camera）。处置：重启设备；钩子脚本第 2–4 段会自动把 functionfs 的 ADB 功能补回配置并重绑 UDC（fe500000.usb）。仍不行时手动执行：')
code('echo "" > /sys/kernel/config/usb_gadget/rockchip/UDC\nsleep 1\necho fe500000.usb > /sys/kernel/config/usb_gadget/rockchip/UDC')
h('6.3 SSH 连不上', 2)
bullet('先 ping 设备 IP——不通多半是设备在重启或换了 IP（DHCP）。')
bullet('ping 通但 2222 拒绝：adb shell 执行 sh /userdisk/skip_re/skip_login.sh 重新拉起 sshd。')
bullet('kex_exchange_identification 断开：多为 adbd 抢占 2222 端口，钩子会自动改抢，等 1 分钟重试。')
h('6.4 完全回滚（移除 root）', 2)
code('chattr -i /userdata/cfg/input-event-daemon.conf\n# 手工删除这一行: 10s = sh /userdisk/skip_re/skip_login.sh\nchattr +i /userdata/cfg/input-event-daemon.conf\nrm -rf /userdisk/skip_re /userdisk/ssh\n# 相机相关（可选）: rm -rf /userdisk/cam; 恢复 camserve.bak')
h('6.5 安全提醒', 2)
bullet('SSH 私钥等同 root 权限，不要上传网盘或聊天工具；泄露后替换 /userdisk/ssh/authorized_keys 即可。')
bullet('删除照片不可恢复（无回收站）；批量操作前先 scp 备份。')
bullet('本手册涉及修改的都在 /userdata 与 /userdisk，系统分区（EROFS 只读）未被改动；如需彻底还原，恢复出厂设置即可清除全部痕迹。')

# ============ 附录 ============
doc.add_page_break()
h('附录 A：skip_login.sh 完整内容（设备实测版）', 1)
code(open(os.path.join(RIG, 'skip_login_full.txt'), encoding='utf-8').read() if os.path.exists(os.path.join(RIG, 'skip_login_full.txt')) else '（见设备 /userdisk/skip_re/skip_login.sh，或正文 2.3 的获取方式）')
h('附录 B：camera.sh 完整内容（设备实测版）', 1)
code(open(os.path.join(RIG, 'camera.sh'), encoding='utf-8', errors='replace').read())
h('附录 C：cam boot.sh 完整内容', 1)
code(open(os.path.join(RIG, 'boot.sh'), encoding='utf-8', errors='replace').read())

out = os.path.join(OUT_DIR, '有道词典笔X7-Root与相机实操手册.docx')
doc.save(out)
print('SAVED', out, os.path.getsize(out))
