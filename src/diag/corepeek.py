import sys
import struct
from elftools.elf.elffile import ELFFile

path = sys.argv[1]
f = open(path, 'rb')
elf = ELFFile(f)
print('arch', elf.get_machine_arch())

maps = []
regs = None
for seg in elf.iter_segments():
    if seg['p_type'] != 'PT_NOTE':
        continue
    for note in seg.iter_notes():
        ntype = note['n_type']
        desc = note['n_desc']
        if ntype == 'NT_PRSTATUS' and regs is None and isinstance(desc, bytes) and len(desc) >= 384:
            signo = struct.unpack_from('<i', desc, 0)[0]
            regs = struct.unpack_from('<34Q', desc, 112)
            print('signal', signo, 'PC', hex(regs[32]), 'LR', hex(regs[30]), 'SP', hex(regs[31]))
        if ntype == 'NT_SIGINFO' and isinstance(desc, bytes):
            print('siginfo hex', desc[:32].hex())
            if len(desc) >= 24:
                print('si_signo', struct.unpack_from('<i', desc, 0)[0],
                      'si_code', struct.unpack_from('<i', desc, 8)[0],
                      'si_addr', hex(struct.unpack_from('<Q', desc, 16)[0]))
        if ntype == 'NT_FILE':
            raw = desc if isinstance(desc, bytes) else None
            if raw is None:
                print('NT_FILE type', type(desc), getattr(desc, 'num_map_entries', '?'))
                try:
                    print('keys', desc.keys())
                except Exception:
                    pass
                continue
            cnt, pagesz = struct.unpack_from('<QQ', raw, 0)
            print('NT_FILE count', cnt, 'pagesize', pagesz)
            off = 16
            ents = []
            for i in range(cnt):
                s, e, fo = struct.unpack_from('<QQQ', raw, off)
                ents.append((s, e, fo))
                off += 24
            names = raw[off:].split(b'\x00')
            for i, (s, e, fo) in enumerate(ents):
                nm = names[i].decode('utf-8', 'replace') if i < len(names) else '?'
                maps.append((s, e, fo, nm))
            pc = regs[32] if regs else 0
            for s, e, fo, nm in maps:
                if s <= pc < e:
                    print('PC module', nm, 'base', hex(s), 'off', hex(pc - s), 'fileoff', hex(fo + pc - s))
