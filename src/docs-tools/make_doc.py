# -*- coding: utf-8 -*-
from docx import Document
from docx.shared import Pt, RGBColor, Cm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.oxml.ns import qn
import datetime

doc = Document()

# 全局字体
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
    return p


def para(text, bold=False, size=10.5, color=None):
    p = doc.add_paragraph()
    r = p.add_run(text)
    r.bold = bold
    r.font.size = Pt(size)
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if color:
        r.font.color.rgb = color
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.line_spacing = 1.35
    return p


def bullet(text, level=0):
    p = doc.add_paragraph(style='List Bullet')
    p.paragraph_format.left_indent = Cm(0.6 + level * 0.6)
    r = p.add_run(text)
    r.font.name = 'Microsoft YaHei'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    r.font.size = Pt(10.5)
    p.paragraph_format.space_after = Pt(2)
    return p


def code(text):
    p = doc.add_paragraph()
    r = p.add_run(text)
    r.font.name = 'Consolas'
    r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Consolas')
    r.font.size = Pt(9)
    r.font.color.rgb = RGBColor(0x2B, 0x2B, 0x2B)
    p.paragraph_format.left_indent = Cm(0.5)
    p.paragraph_format.space_after = Pt(6)
    pPr = p._p.get_or_add_pPr()
    shd = pPr.makeelement(qn('w:shd'), {qn('w:fill'): 'F3F4F6'})
    pPr.append(shd)
    return p


def table(headers, rows, widths=None):
    t = doc.add_table(rows=1, cols=len(headers))
    t.style = 'Table Grid'
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    hdr = t.rows[0].cells
    for i, htext in enumerate(headers):
        hdr[i].text = ''
        p = hdr[i].paragraphs[0]
        r = p.add_run(htext)
        r.bold = True
        r.font.size = Pt(9.5)
        r.font.name = 'Microsoft YaHei'
        r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    for row in rows:
        cells = t.add_row().cells
        for i, val in enumerate(row):
            cells[i].text = ''
            p = cells[i].paragraphs[0]
            r = p.add_run(str(val))
            r.font.size = Pt(9)
            r.font.name = 'Microsoft YaHei'
            r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
    if widths:
        for row in t.rows:
            for i, w in enumerate(widths):
                row.cells[i].width = Cm(w)
    doc.add_paragraph()
    return t


# 封面
p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('网易有道词典笔 X7\n相册服务与设备改造方案')
r.bold = True
r.font.size = Pt(22)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')
p.paragraph_format.space_before = Pt(120)
p.paragraph_format.space_after = Pt(18)

p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
r = p.add_run('设备型号 YDPX7-1 ｜ 序列号 <DEVICE_SERIAL>\n文档日期 2026-11-21')
r.font.size = Pt(11)
r.font.color.rgb = RGBColor(0x6B, 0x74, 0x80)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')

doc.add_page_break()

# 1
h('1. 目标与结论', 1)
para('目标：在词典笔上管理相机拍摄的照片，能够查看、下载、删除。经过三种方案对比，最终采用“网页相册”方案：服务运行在词典笔本地，通过局域网在手机或电脑浏览器访问，完全不接管词典笔屏幕。')
para('结论：', bold=True)
bullet('不使用词典笔本地 UI 显示照片，避免与厂商主界面争抢显示通道。')
bullet('相册服务提供查看、下载、删除三种能力，无上传、无编辑。')
bullet('删除同时清理本地原图与缩略图缓存，立即释放存储。')
bullet('服务随开机自动启动，重启后自动恢复。')

# 2
h('2. 设备与系统现状', 1)
table(
    ['项目', '实测值', '来源'],
    [
        ['型号 / 序列号', 'YDPX7-1 / <DEVICE_SERIAL>', '设备信息'],
        ['SoC', 'Rockchip RK3562，4×Cortex-A53', '/proc/cpuinfo'],
        ['内存', '1,016,288 kB（约 1 GB）', '/proc/meminfo'],
        ['系统', 'Buildroot 2021.11，aarch64，glibc', '根文件系统'],
        ['内核', 'Linux 5.10.160', 'uname -a'],
        ['屏幕', '480×960，DSI-1 接口', 'DRM modes'],
        ['触摸', 'hyn_ts，/dev/input/event4', '/proc/bus/input/devices'],
        ['照片目录', '/userdisk/photos（2592×1944 JPEG）', '文件系统'],
        ['视频目录', '/userdisk/videos（MP4）', '文件系统'],
        ['主界面进程', '/usr/bin/miniapp（静态链接）', 'ps / ldd'],
        ['显示占用', 'miniapp 持有 /dev/dri/card0、card1 并 mmap 帧缓冲', '/proc/<pid>/fd、maps'],
    ],
    widths=[3.2, 8.6, 4.6],
)
para('关键机制：/usr/bin/runDictPen 负责守护 miniapp。脚本中记录崩溃时间，若 15 秒内连续崩溃超过 5 次，会执行 update_engine --misc=clear 并重启设备。这解释了部分“周期性重启”现象。')

# 3
h('3. 方案选型', 1)
h('3.1 方案 A：独立 DRM 看图程序（已放弃）', 2)
para('思路是用 C 程序直接打开 /dev/dri/card0，申请帧缓冲并显示照片，触摸翻页。已交叉编译出静态程序 /userdisk/bin/photoview。')
para('放弃原因：')
bullet('DRM 枚举到 1 个 connector、1 个 crtc、2 个 encoder，但连接器未绑定可用 CRTC，程序在初始化阶段报 no crtc 退出，未成功出图。')
bullet('即使修好，DRM master 是独占的：程序一旦 SETCRTC，就会夺走 miniapp 的画面，可能触发其崩溃并连带触发重启保护。')

h('3.2 方案 B：厂商 LVGL 路线（不可行）', 2)
para('设备内存在 /usr/lib/liblvgl.so，但实测：')
bullet('主界面 /usr/bin/miniapp 为静态链接，ldd 无任何动态依赖。')
bullet('miniapp 内不含 lv_ 前缀符号（strings 统计为 0），说明它没有使用 LVGL。')
bullet('没有任何进程加载 liblvgl.so；该库应为其他机型遗留。')
bullet('/oem/YoudaoDictPen/output 下没有 JS/HTML 页面或插件机制。')
para('因此不存在“往厂商页面里加一个相册页”的入口，此方案排除。')

h('3.3 方案 C：网页相册（已采用）', 2)
para('在词典笔本地运行一个轻量 HTTP 服务，手机或电脑通过局域网访问。完全不触碰屏幕、不依赖厂商 UI、不引入显示冲突。')

# 4
h('4. 相册服务设计', 1)
para('实现为单文件 C 程序，使用 zig 交叉编译为 aarch64 静态二进制（musl），不依赖设备上的第三方库；缩略图调用设备自带的 ffmpeg 生成。')
h('4.1 路由表', 2)
table(
    ['路由', '方法', '作用', '说明'],
    [
        ['/', 'GET', '相册首页', '照片与视频网格，含缩略图和“删”按钮'],
        ['/t/<名称>', 'GET', '缩略图', '首次访问时用 ffmpeg 生成 320px 缩略图并缓存'],
        ['/p/<名称>', 'GET', '查看图片', '原图内联显示'],
        ['/d/<名称>', 'GET', '下载', 'Content-Disposition: attachment'],
        ['/v/<名称>', 'GET', '播放视频', '支持 Range 请求，可拖动进度'],
        ['/view?f=<名称>', 'GET', '大图页', '下载原图 / 删除照片 / 返回相册'],
        ['/del', 'POST', '删除', '参数 f=文件名，t=p|v；删除原文件与缩略图缓存'],
    ],
    widths=[3.4, 1.6, 2.6, 8.8],
)
h('4.2 安全与边界', 2)
bullet('文件名白名单校验：仅允许字母、数字、点、下划线、短横线，拒绝 “..” 与路径分隔符，防止目录穿越。')
bullet('只允许删除 /userdisk/photos 与 /userdisk/videos 下、扩展名匹配的图片或视频。')
bullet('没有上传、重命名、编辑接口；除 /del 外全部为只读 GET。')
bullet('删除为直接 unlink，无回收站，网页确认框是唯一防线。')

h('4.3 缩略图机制', 2)
para('首次请求 /t/<名称> 时，服务 fork 出 ffmpeg 生成 320px 宽缩略图，写入 /userdisk/cam/thumbs 后返回；后续请求直接读缓存。删除照片时同步删除对应缓存。')
para('实现细节：服务设置了 SIGCHLD 忽略，无法 waitpid，因此改为轮询等待输出文件出现后再改名，避免读到未写完的文件。ffmpeg 输出使用 -f image2 显式指定格式，否则 .tmp 扩展名会导致“无法推断输出格式”。')

# 5
h('5. 部署与保活', 1)
table(
    ['项目', '位置', '说明'],
    [
        ['服务二进制', '/userdisk/cam/camserve', '替换原 Go 版服务，原文件备份为 camserve.bak'],
        ['源码备份', '/userdisk/cam/album.c', '设备本地留档，防止电脑端文件丢失'],
        ['启动脚本', '/userdisk/cam/boot.sh', '开机拉起 8080、8090 两个入口和 camwatch'],
        ['缩略图缓存', '/userdisk/cam/thumbs', '按文件名缓存，删除照片时同步清理'],
        ['SSH 服务', '端口 2222 / 2223', '由开机钩子 /userdisk/skip_re/skip_login.sh 启动'],
        ['SSH 公钥', '/userdisk/ssh/authorized_keys', '本机私钥位于 C:\\Users\\33132\\.ydpen\\id_ed25519'],
    ],
    widths=[3.0, 6.2, 7.2],
)
para('访问地址：')
code('http://<DEVICE_IP>:8080/\nhttp://<DEVICE_IP>:8090/')
para('两个端口是同一服务的两个监听实例，数据完全一致；保留两个入口是为了避开浏览器缓存或单端口异常。')

# 6
h('6. 验证记录', 1)
h('6.1 接口验证（curl）', 2)
table(
    ['检查项', '结果', '证据'],
    [
        ['相册首页', '200', '返回 13 张照片、5 个视频的 HTML'],
        ['缩略图', '200，9292 字节', '首次生成后命中缓存'],
        ['下载', '200 + attachment', 'Content-Disposition: attachment'],
        ['视频 Range', '206，1024 字节', 'Content-Range 正常'],
        ['删除测试', '303 跳转', '测试图 zz_deltest.jpg 原图与缩略图均消失'],
        ['删除后计数', '恢复为 13 张', '相册页计数同步更新'],
    ],
    widths=[3.4, 4.0, 9.0],
)
h('6.2 浏览器验证', 2)
bullet('打开 http://<DEVICE_IP>:8090/，相册正常渲染 13 张照片缩略图。')
bullet('13 个照片卡片全部包含可见的“删”按钮（DOM 属性与截图双重确认）。')
bullet('点开照片后，大图页显示“下载原图 / 删除照片 / 返回相册”三个按钮。')
bullet('验证过程未点击任何删除按钮，数据未被改动。')
para('截图：album_verify/gallery_all_rows_buttons.jpg、album_verify/photo_view_buttons.jpg。', size=9, color=RGBColor(0x6B, 0x74, 0x80))

# 7
h('7. 已知问题与风险', 1)
table(
    ['问题', '现状与证据', '影响与处置'],
    [
        ['设备周期性重启', 'runDictPen 中“15 秒内崩溃 5 次即 reboot”的逻辑；具体崩溃根因未闭环（推测与 miniapp 崩溃有关）', '相册服务由 boot.sh 自动拉起，重启后自动恢复；重启期间网页短暂不可用'],
        ['USB 枚举为 UVC 摄像头', 'VID_3196&PID_0244 下仅有 MI_00（HD Camera），无 ADB 接口（推测由相机 gadget 设置导致）', 'ADB 暂不可用；SSH 与网页相册不受影响'],
        ['本机清理软件删除工作区目录', '工作区 ssh、rig 目录被删除两次，源码与私钥丢失', '源码已备份到设备 /userdisk/cam/album.c；私钥移至 C:\\Users\\33132\\.ydpen'],
        ['360 手机助手占用 ADB 端口', '360MobileSrv.exe 监听本机 5037，adb 客户端版本不匹配', '仅影响 USB 调试，不影响相册与 SSH'],
        ['删除不可恢复', '服务直接 unlink，无回收站', '网页确认框为唯一防线，误删需从备份恢复'],
    ],
    widths=[3.6, 7.4, 5.4],
)

# 8
h('8. 操作手册', 1)
h('8.1 日常使用', 2)
bullet('手机或电脑连接与词典笔相同的局域网。')
bullet('浏览器打开 http://<DEVICE_IP>:8090/。')
bullet('点缩略图查看大图；“下载原图”保存到本地；“删除照片”确认后删除。')
h('8.2 恢复原始服务（如需回滚）', 2)
code('ssh -p 2222 -i C:\\Users\\33132\\.ydpen\\id_ed25519 root@<DEVICE_IP>\n'
     'for p in $(pidof camserve); do kill -9 $p; done\n'
     'cp -f /userdisk/cam/camserve.bak /userdisk/cam/camserve\n'
     'setsid /userdisk/cam/camserve 8080 </dev/null >>/userdisk/cam/camserve.log 2>&1 &')
h('8.3 重新安装 SSH 公钥（私钥丢失时）', 2)
para('需要能执行命令的通道（USB ADB 或设备端其他 shell），执行：')
code("echo 'ssh-ed25519 <PUBLIC_KEY_REDACTED> <USER>@<HOST_NAME>' \\\n"
     '  >> /userdisk/ssh/authorized_keys')

# 9
h('9. 后续可选项', 1)
bullet('排查并修复周期性重启：抓取 /userdata/applog/DictPen_*.log 与 /userdisk/corefile 下的 core，确认 miniapp 崩溃原因。')
bullet('恢复 ADB：在设备端解绑 UVC gadget 或重启后确认 USB 功能配置，必要时修改开机脚本。')
bullet('在词典笔本地看图：需要接管显示通道，风险高，暂不建议。')
bullet('照片自动归档：按日期分目录、定期清理，进一步降低存储压力。')

# 结尾
doc.add_paragraph()
p = doc.add_paragraph()
r = p.add_run('说明：文中标注“推测”的内容为依据现有证据的判断，尚未通过实验确认；其余数据均来自设备实测或文件系统。')
r.font.size = Pt(9)
r.italic = True
r.font.color.rgb = RGBColor(0x6B, 0x74, 0x80)
r.font.name = 'Microsoft YaHei'
r._element.rPr.rFonts.set(qn('w:eastAsia'), 'Microsoft YaHei')

out = r'c:\Users\33132\Downloads\temp_20261113_01\词典笔相册方案说明.docx'
doc.save(out)
print('SAVED', out)
