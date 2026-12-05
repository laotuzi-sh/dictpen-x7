import sys
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM

def disasm(path, symname, n=140):
    f = open(path, "rb")
    elf = ELFFile(f)
    syms = elf.get_section_by_name(".symtab")
    target = None
    for s in syms.iter_symbols():
        if s.name == symname:
            target = s
            break
    if target is None:
        print("symbol not found", symname)
        return
    sec = elf.get_section(target["st_shndx"])
    base = target["st_value"]
    data = sec.data()[base:base + n * 4]
    print("=== %s %s sec=%s addr=0x%x size=%d" % (path, symname, sec.name, base, target["st_size"]))
    md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
    for ins in md.disasm(data, base):
        mark = ""
        if ins.mnemonic in ("ldr", "str", "ldrb", "strb", "ldp", "stp") and "#" in ins.op_str:
            mark = "   <-- mem"
        print("  0x%05x  %-8s %s%s" % (ins.address, ins.mnemonic, ins.op_str, mark))
    f.close()

p = sys.argv[1]
disasm(p, "mpp_dev_open", int(sys.argv[2]) if len(sys.argv) > 2 else 120)
