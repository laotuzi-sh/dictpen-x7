# -*- coding: utf-8 -*-
from docx import Document
from docx.shared import Pt, RGBColor, Cm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn

doc = Document()
style = doc.styles['Normal']
style.font.name = 'Microsoft YaHei'
style.font.size = Pt(10.5)
style._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')

for section in doc.sections:
    section.top_margin = Cm(2.2)
    section.bottom_margin = Cm(2.2)
    section.left_margin = Cm(2.4)
    section.right_margin = Cm(2.4)


def h(text, level=1):
    p = doc.add_heading(text, level=level)
    for r in p.runs:
        r.font.name = 'Microsoft YaHei'
        r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
        r.font.color.rgb = RGBColor(0x1F, 0x2A, 0x36)


def para(text, bold=False, size=10.5, color=None, italic=False):
    p = doc.add_paragraph()
    r = p.add_run(text)
    r.bold = bold
    r.italic = italic
    r.font.size = Pt(size)
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if color:
        r.font.color.rgb = color
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.line_spacing = 1.35


def bullet(text):
    p = doc.add_paragraph(style='List Bullet')
    p.paragraph_format.left_indent = Cm(0.6)
    r = p.add_run(text)
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    r.font.size = Pt(10.5)
    p.paragraph_format.space_after = Pt(2)


def code(text):
    p = doc.add_paragraph()
    r = p.add_run(text)
    r.font.name = 'Consolas'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Consolas')
    r.font.size = Pt(9)
    p.paragraph_format.left_indent = Cm(0.5)
    p.paragraph_format.space_after = Pt(6)
    pPr = p._p.get_or_add_pPr()
    pPr.append(pPr.makeelement(qn('w:shd'), {qn('w:fill'): 'F3F4F6'}))


def table(headers, rows, widths=None):
    t = doc.add_table(rows=1, cols=len(headers))
    t.style = 'Table Grid'
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    for i, htext in enumerate(headers):
        cell = t.rows[0].cells[i]
        cell.text = ''
        r = cell.paragraphs[0].add_run(htext)
        r.bold = True
        r.font.size = Pt(9.5)
        r.font.name = 'Microsoft YaHei'
        r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    for row in rows:
        cells = t.add_row().cells
        for i, val in enumerate(row):
            cells[i].text = ''
            r = cells[i].paragraphs[0].add_run(str(val))
            r.font.size = Pt(9)
            r.font.name = 'Microsoft YaHei'
            r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if widths:
        for row in t.rows:
            for i, w in enumerate(widths):
                row.cells[i].width = Cm(w)
    doc.add_paragraph()


# 封面
p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('网易有道词典笔 X7\nRoot 获取与持久化说明')
r.bold = True
r.font.size = Pt(22)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
p.paragraph_format.space_before = Pt(130)
p.paragraph_format.space_after = Pt(16)

p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('设备型号 YDPX7-1 ｜ 序列号 <DEVICE_SERIAL>\n文档日期 2026-11-21')
r.font.size = Pt(11)
r.font.color.rgb = RGBColor(0x6B, 0x74, 0x80)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')

doc.add_page_break()

h('1. 结论', 1)
para('设备已取得 root 权限，并且具备重启后自动恢复的能力。当前登录身份实测为：')
code('uid=0(root) gid=0(root) groups=0(root),10(wheel)')
para('持久化不依赖修改只读系统分区（rootfs 为 EROFS，不可写），而是利用厂商自带的 input-event-daemon 配置，让设备在运行期间以 root 身份执行 /userdisk 下的脚本。该配置行已加不可变属性，防止被覆盖。')

h('2. 初次提权路径', 1)
h('2.1 厂商 OTA 客户端', 2)
para('设备内置 AB Update 的 OTA 客户端，会定期向云端查询版本。设备日志中的实际请求为：')
code('POST /product/1715159243/b818ddbbf6baa464/ota/checkVersion HTTP/1.1\nHost: iotapi.abupdate.com\nAccept: */*\nContent-Type: application/json')
para('证据：/userdata/applog/ota.log（2026-11-21 13:17:47 的记录，HTTP 200）。OTA 由独立进程执行，权限为 root。')

h('2.2 投放 payload', 2)
para('利用点：让设备从自建服务拉取一个伪造的 OTA 包，包内 payload 由 OTA 流程以 root 执行。执行内容包括写入 ADB 免密标记、启动 sshd、把 hook 写入 input-event-daemon 配置并加锁。')
para('说明：该步骤的依据是本次操作的会话记录，相关本地工件（OTA 元数据、payload.sh）已被清理，未在设备上二次复核。设备端可复核的痕迹是：')
bullet('/userdata/applog/ 下存在多次 ota_download_*.log（2026-11-14 至 2026-11-20）。')
bullet('OTA 客户端当前仍指向 iotapi.abupdate.com，说明设备已恢复正常 OTA 源。')
para('提示：此路径依赖伪造 OTA 包并通过厂商校验，属于一次性提权手段；持久化依赖的是第 3 节的 hook，与 OTA 无关。', italic=True, size=9.5)

h('3. 持久化机制（已验证）', 1)
h('3.1 触发点', 2)
para('配置文件 /userdata/cfg/input-event-daemon.conf 第 29 行：')
code('29:10s = sh /userdisk/skip_re/skip_login.sh')
para('该文件属性：')
code('----i---------e------- /userdata/cfg/input-event-daemon.conf')
para('其中 i 表示 immutable（不可变），即使 root 也需要先 chattr -i 才能修改，可防止厂商 OTA 或应用层误改。')
para('关于 “10s” 的确切语义：从配置形式看应为空闲计时触发（推测）。实测该 hook 会重复执行，/userdisk/diag/boot.log 中相邻记录间隔 38 秒至 234 秒不等，并非固定 10 秒。无论触发语义如何，执行身份都是 root，这一点已由脚本产生的文件与进程证实。')

h('3.2 Hook 脚本', 2)
para('脚本路径 /userdisk/skip_re/skip_login.sh，主要动作：')
table(
    ['序号', '动作', '目的'],
    [
        ['1', 'touch /tmp/.adb_auth_verified、/userdata/.adb_auth_verified 并 chmod 666', '保持 ADB 免密标记，避免每次重新授权'],
        ['2', 'mkdir -p /run/sshd 并启动 /sbin/sshd -f /userdisk/ssh/sshd_config', '恢复 SSH 通道'],
        ['3', 'bind-mount /userdisk/net/adbd_tcp_port.sh 覆盖 /etc/profile.d/adbd_tcp_port.sh', '关闭局域网 5555，仅保留 USB ADB'],
        ['4', '挂载 functionfs，补 ffs.adb 功能，按需重启 adbd 并重绑 UDC', '修复 USB ADB 复合设备'],
        ['5', '执行 /userdisk/net/netopt.sh 与 netwatch.sh', '网络参数优化与换网自动重跑'],
        ['6', '启动 /userdisk/diag/monwatch.sh', '诊断采集守护'],
        ['7', '执行 /userdisk/cam/boot.sh', '启动相册服务 8080/8090 与 camwatch'],
    ],
    widths=[1.3, 8.6, 6.5],
)
para('每次执行都会向 /userdisk/diag/boot.log 追加一行：')
code('Sat Nov 21 21:20:54 CST 2026 skip_login hook: sshd + adb(usb-only) + netopt')

h('3.3 SSH 免密登录', 2)
para('SSH 配置由 /userdisk/ssh/setup.sh 生成，关键项：')
table(
    ['配置项', '值'],
    [
        ['Port', '2222（配置末尾另有一行 2223，实际两个端口都监听）'],
        ['HostKey', '/userdisk/ssh/ssh_host_ed25519_key'],
        ['AuthorizedKeysFile', '/userdisk/ssh/authorized_keys'],
        ['PermitRootLogin', 'yes'],
        ['PubkeyAuthentication', 'yes'],
        ['PasswordAuthentication', 'no'],
        ['UsePAM', 'no'],
    ],
    widths=[4.2, 11.8],
)
para('本机私钥保存在 C:\\Users\\33132\\.ydpen\\id_ed25519（不放在工作区，避免被清理软件删除）。')

h('4. 验证方法', 1)
para('以下命令均可直接复核：')
code('ssh -p 2222 -i C:\\Users\\33132\\.ydpen\\id_ed25519 root@<DEVICE_IP> id\n'
     'ssh ... "grep -n skip_login /userdata/cfg/input-event-daemon.conf"\n'
     'ssh ... "lsattr /userdata/cfg/input-event-daemon.conf"\n'
     'ssh ... "tail -3 /userdisk/diag/boot.log"')
para('预期：id 返回 uid=0；配置第 29 行存在；lsattr 含 i 标志；boot.log 持续出现 skip_login hook 记录。')

h('5. 风险与回滚', 1)
h('5.1 风险', 2)
bullet('root 通道通过 Wi-Fi 暴露：任何拿到私钥的人在同一局域网内都可登录。私钥泄露后应立即更换 authorized_keys。')
bullet('hook 以 root 反复执行，脚本被篡改会直接影响系统；/userdisk 可写，需注意权限。')
bullet('input-event-daemon 配置加了 immutable，修改前必须 chattr -i，否则会报 Operation not permitted。')
bullet('设备存在周期性重启（与 miniapp 崩溃计数保护有关），root 本身不受影响，但会中断正在进行的操作。')

h('5.2 回滚（移除 root 持久化）', 2)
code('chattr -i /userdata/cfg/input-event-daemon.conf\n'
     '# 删除第 29 行：10s = sh /userdisk/skip_re/skip_login.sh\n'
     'chattr +i /userdata/cfg/input-event-daemon.conf\n'
     'rm -f /userdisk/skip_re/skip_login.sh')
para('回滚后重启，设备不再自动启动 sshd / ADB 修复逻辑；已建立的 SSH 会话不受影响，直到断开。')

h('6. 证据清单', 1)
table(
    ['证据', '位置', '说明'],
    [
        ['root 身份', 'id 命令输出', 'uid=0(root)'],
        ['触发配置', '/userdata/cfg/input-event-daemon.conf:29', '10s = sh /userdisk/skip_re/skip_login.sh'],
        ['不可变属性', 'lsattr 输出', '----i---------e-------'],
        ['Hook 脚本', '/userdisk/skip_re/skip_login.sh', 'SSH、ADB、网络、诊断、相册启动'],
        ['SSH 配置', '/userdisk/ssh/setup.sh、sshd_config', '端口 2222/2223，仅公钥登录'],
        ['执行记录', '/userdisk/diag/boot.log', '多次 skip_login hook 记录'],
        ['OTA 客户端', '/userdata/applog/ota.log', 'AB Update，iotapi.abupdate.com'],
        ['OTA 下载记录', '/userdata/applog/ota_download_*.log', '2026-11-14 至 2026-11-20 多次'],
    ],
    widths=[3.4, 7.2, 5.8],
)

doc.add_paragraph()
p = doc.add_paragraph()
r = p.add_run('说明：第 2 节“初次提权路径”依据会话记录整理，相关工件已被清理，未在设备上复核；第 3 节及以后的全部结论均有设备端命令输出或文件内容作为依据。')
r.font.size = Pt(9)
r.italic = True
r.font.color.rgb = RGBColor(0x6B, 0x74, 0x80)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')

out = r'c:\Users\33132\Downloads\temp_20261113_01\词典笔Root获取与持久化说明.docx'
doc.save(out)
print('SAVED', out)
