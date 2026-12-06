# -*- coding: utf-8 -*-
# 从 gc05a2 KO 的 .rodata 中定位寄存器表，比较 0x0101 镜像/翻转位
import sys

GLOBAL_PAT = bytes.fromhex('1503d400060d0100700a8000')  # {0x0315,0xd4},{0x0d06,0x01},{0x0a70,0x80}
M720_PAT_NEW = bytes.fromhex('8400210035010500')        # 新 720p 表首两项 {0x0084,0x21},{0x0135,0x05}
M720_PAT_OLD = bytes.fromhex('3501050018800000')        # 旧 720p 表可能首两项 {0x0135,0x05},{0x0218,0x80}


def parse_table(data, idx):
    entries = []
    off = idx
    while off + 4 <= len(data):
        addr = data[off] | (data[off + 1] << 8)
        val = data[off + 2]
        entries.append((off, addr, val))
        if addr == 0xFFFF:
            break
        off += 4
    return entries


def load(path):
    data = open(path, 'rb').read()
    idx = data.find(GLOBAL_PAT)
    print('== %s size=%d global_tbl_off=%s' % (path, len(data), idx if idx >= 0 else 'NOT FOUND'))
    if idx < 0:
        return None, data
    ents = parse_table(data, idx)
    print('   global entries=%d (含 REG_NULL)' % len(ents))
    print('   0x0101 -> %s' % [(hex(o), hex(v)) for o, a, v in ents if a == 0x0101])
    print('   first6: %s' % [(hex(a), hex(v)) for _, a, v in ents[:6]])
    print('   around 0x0101: %s' % [(hex(a), hex(v)) for _, a, v in ents if 0x00f0 <= a <= 0x0110][:20])
    for name, pat in (('720new', M720_PAT_NEW), ('720old', M720_PAT_OLD)):
        p = data.find(pat)
        print('   %s pattern at %s' % (name, p))
        if p >= 0:
            e = parse_table(data, p)
            print('     entries=%d first8=%s last4=%s' % (len(e), [(hex(a), hex(v)) for _, a, v in e[:8]], [(hex(a), hex(v)) for _, a, v in e[-4:]]))
            print('     0x0101 -> %s' % [(hex(o), hex(v)) for o, a, v in e if a == 0x0101])
    return ents, data


if __name__ == '__main__':
    tabs = {}
    for p in sys.argv[1:]:
        ents, data = load(p)
        if ents:
            tabs[p] = ents
    if len(tabs) == 2:
        (p1, e1), (p2, e2) = list(tabs.items())
        d1 = {}
        d2 = {}
        for _, a, v in e1:
            if a != 0xFFFF:
                d1.setdefault(a, []).append(v)
        for _, a, v in e2:
            if a != 0xFFFF:
                d2.setdefault(a, []).append(v)
        keys = sorted(set(d1) | set(d2))
        diff = [(hex(k), [hex(x) for x in d1.get(k, [])], [hex(x) for x in d2.get(k, [])]) for k in keys if d1.get(k) != d2.get(k)]
        print('\n== 全局表差异 %s vs %s: %d 处' % (p1, p2, len(diff)))
        for row in diff:
            print('   addr %s old=%s new=%s' % row)
