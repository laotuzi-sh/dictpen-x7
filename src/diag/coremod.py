import sys
import struct
from elftools.elf.elffile import ELFFile

f = open(sys.argv[1], 'rb')
elf = ELFFile(f)
regs = None
for seg in elf.iter_segments():
    if seg['p_type'] != 'PT_NOTE':
        continue
    for note in seg.iter_notes():
        if note['n_type'] == 'NT_PRSTATUS' and regs is None and isinstance(note['n_desc'], bytes):
            regs = struct.unpack_from('<34Q', note['n_desc'], 112)
        if note['n_type'] == 'NT_FILE':
            d = note['n_desc']
            print('keys', list(d.keys()))
            pc = regs[32]
            ents = d['Elf_Nt_File_Entry']
            names = None
            for k in d.keys():
                if 'ame' in k or 'path' in k:
                    names = d[k]
                    print('names key', k, 'len', len(names))
            for i, e in enumerate(ents):
                if e['vm_start'] <= pc < e['vm_end']:
                    print('hit idx', i, 'start', hex(e['vm_start']), 'end', hex(e['vm_end']),
                          'page_off', e['page_offset'])
                    if names is not None and i < len(names):
                        nm = names[i]
                        print('module', nm.decode('utf-8', 'replace') if isinstance(nm, bytes) else nm)
                    break
