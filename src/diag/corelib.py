import sys
from elftools.elf.elffile import ELFFile
import capstone

path, vaddr = sys.argv[1], int(sys.argv[2], 16)
f = open(path, 'rb')
elf = ELFFile(f)
best = None
for sec in elf.iter_sections():
    if sec['sh_type'] not in ('SHT_SYMTAB', 'SHT_DYNSYM'):
        continue
    for s in sec.iter_symbols():
        v = s['st_value']
        sz = s['st_size']
        if v and v <= vaddr < v + max(sz, 1):
            if best is None or v > best[1]:
                best = (s.name, v, sz)
if best:
    print('symbol %s +0x%x (size 0x%x)' % (best[0], vaddr - best[1], best[2]))
else:
    print('symbol not found (stripped or outside symtab)')

for seg in elf.iter_segments():
    if seg['p_type'] == 'PT_LOAD' and seg['p_vaddr'] <= vaddr < seg['p_vaddr'] + seg['p_filesz']:
        off = seg['p_offset'] + vaddr - seg['p_vaddr']
        f.seek(off - 16)
        code = f.read(64)
        md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
        md.detail = False
        for ins in md.disasm(code, vaddr - 16):
            print('0x%x: %-8s %s' % (ins.address, ins.mnemonic, ins.op_str))
        break
