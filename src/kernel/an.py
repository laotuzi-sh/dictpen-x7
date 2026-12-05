import struct, sys, os

def parse_elf(path):
    d = open(path, 'rb').read()
    assert d[:4] == b'\x7fELF' and d[4] == 2 and d[5] == 1, 'not ELF64LE'
    e_shoff = struct.unpack_from('<Q', d, 0x28)[0]
    e_shentsize = struct.unpack_from('<H', d, 0x3A)[0]
    e_shnum = struct.unpack_from('<H', d, 0x3C)[0]
    e_shstrndx = struct.unpack_from('<H', d, 0x3E)[0]
    secs = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        name, typ, flags, addr, soff, size, link, info, align, entsize = struct.unpack_from('<IIQQQQIIQQ', d, off)
        secs.append(dict(idx=i, name_off=name, type=typ, flags=flags, addr=addr, off=soff,
                         size=size, link=link, info=info, align=align, entsize=entsize))
    shstr = secs[e_shstrndx]
    tab = d[shstr['off']:shstr['off'] + shstr['size']]
    def sname(o):
        e = tab.find(b'\0', o)
        return tab[o:e].decode('latin1')
    for s in secs:
        s['name'] = sname(s['name_off'])
    # symbol tables
    symtabs = {}
    for s in secs:
        if s['type'] == 2:  # SYMTAB
            strtab = secs[s['link']]
            strs = d[strtab['off']:strtab['off'] + strtab['size']]
            syms = []
            for j in range(s['size'] // s['entsize']):
                o = s['off'] + j * s['entsize']
                st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from('<IBBHQQ', d, o)
                e = strs.find(b'\0', st_name)
                nm = strs[st_name:e].decode('latin1')
                syms.append(dict(name=nm, info=st_info, shndx=st_shndx, value=st_value, size=st_size))
            symtabs[s['name']] = syms
    return d, secs, symtabs

def dump(path):
    d, secs, symtabs = parse_elf(path)
    print('####', os.path.basename(path), 'size', len(d))
    byname = {s['name']: s for s in secs}
    tm = byname.get('.gnu.linkonce.this_module')
    print('this_module size = 0x%x' % tm['size'])
    syms = symtabs.get('.symtab', [])
    sym_of = {}
    for s in syms:
        if s['name']:
            sym_of.setdefault(s['name'], s)
    # find rela sections of this_module
    rela = [s for s in secs if s['name'].startswith('.rela.gnu.linkonce.this_module')]
    for r in rela:
        print('--', r['name'], 'entries', r['size'] // r['entsize'])
        entries = []
        for j in range(r['size'] // r['entsize']):
            o = r['off'] + j * r['entsize']
            r_off, r_info, r_add = struct.unpack_from('<QQq', d, o)
            sym_idx = r_info >> 32
            typ = r_info & 0xffffffff
            tgt = syms[sym_idx]['name'] if sym_idx < len(syms) else '?'
            entries.append((r_off, typ, tgt, r_add))
        for e in entries:
            print('   off=0x%03x type=%d sym=%s addend=%d' % e)
    # interesting symbols
    for n in ['init_module', 'cleanup_module', 'module_init', 'module_exit']:
        if n in sym_of:
            s = sym_of[n]
            print('sym %-16s shndx=%d value=0x%x size=0x%x' % (n, s['shndx'], s['value'], s['size']))
    # raw head of this_module
    print('this_module head:', d[tm['off']:tm['off']+64].hex())
    # name string inside section
    idx = d.find(b'\x00', tm['off'])
    print('name bytes:', d[tm['off']:idx])
    return

for p in sys.argv[1:]:
    dump(p)
